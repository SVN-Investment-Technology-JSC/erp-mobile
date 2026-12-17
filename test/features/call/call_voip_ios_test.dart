import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/call/presentation/call_voip_ios.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('CallVoipAction.tryParse', () {
    test('đọc đủ trường của thao tác CallKit do native xếp hàng', () {
      final action = CallVoipAction.tryParse({
        'callId': 'c1',
        'action': 'accept',
        'caller': 'Nguyễn A',
        'expiresAtMs': 1765280000000,
      });
      expect(action, isNotNull);
      expect(action!.callId, 'c1');
      expect(action.action, 'accept');
      expect(action.caller, 'Nguyễn A');
      expect(action.expiresAtMs, 1765280000000);
    });

    test('nhận expiresAtMs dạng chuỗi, thiếu thì 0', () {
      expect(CallVoipAction.tryParse({'callId': 'c1', 'action': 'decline', 'expiresAtMs': '42'})!.expiresAtMs, 42);
      expect(CallVoipAction.tryParse({'callId': 'c1', 'action': 'end'})!.expiresAtMs, 0);
    });

    test('bỏ gói hỏng: thiếu callId, thao tác lạ, không phải Map', () {
      expect(CallVoipAction.tryParse({'action': 'accept'}), isNull);
      expect(CallVoipAction.tryParse({'callId': 'c1', 'action': 'hold'}), isNull);
      expect(CallVoipAction.tryParse({'callId': 'c1', 'action': 'mute'})!.action, 'mute', reason: 'nút tắt tiếng CallKit');
      expect(CallVoipAction.tryParse({'action': 'unmute'}), isNull);
      final back = CallVoipAction.tryParse({'action': 'callback', 'conversationId': 'conv9', 'video': true, 'caller': 'Bob'})!;
      expect(back.conversationId, 'conv9');
      expect(back.video, isTrue);
      expect(CallVoipAction.tryParse({'action': 'callback'}), isNull, reason: 'gọi lại phải có hội thoại');
      expect(CallVoipAction.tryParse('c1'), isNull);
      expect(CallVoipAction.tryParse(null), isNull);
    });
  });

  group('CallVoipIos ngoài iOS', () {
    const channel = MethodChannel('ep_call/voip');
    final calls = <MethodCall>[];

    setUp(() {
      calls.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return null;
      });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
    });

    test('máy test (không phải iOS) không gọi kênh native và không có VoIP', () async {
      await CallVoipIos.init();
      expect(await CallVoipIos.takePending(), isEmpty);
      await CallVoipIos.endCall('c1');
      expect(calls, isEmpty);
      expect(CallVoipIos.ringsViaCallKit, isFalse);
      expect(CallVoipIos.token, isNull);
    });
  });

  group('apnsSandboxFor', () {
    test('theo hồ sơ ký: development là sandbox (kể cả bản Release cài từ Xcode), production thì không', () {
      expect(apnsSandboxFor('development', debugBuild: false), isTrue);
      expect(apnsSandboxFor(' Production ', debugBuild: true), isFalse);
    });

    test('không đọc được (bản native cũ): đoán theo Debug như trước', () {
      expect(apnsSandboxFor(null, debugBuild: true), isTrue);
      expect(apnsSandboxFor('', debugBuild: false), isFalse);
    });
  });
}
