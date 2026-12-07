import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/call/domain/call_audio_logic.dart';
import 'package:power_quality_analysis/features/call/domain/call_incoming_logic.dart';
import 'package:power_quality_analysis/features/call/domain/call_models.dart';
import 'package:power_quality_analysis/features/call/domain/call_push_logic.dart';

CallState call({String mode = 'pair', int people = 2, String? meetingId}) => CallState(
      callId: 'c1',
      conversationId: 'conv1',
      media: CallMedia.audio,
      initiatorId: 'u0',
      hostId: 'u0',
      mode: mode,
      status: 'ringing',
      participants: [for (var i = 0; i < people; i++) CallParticipant(userId: 'u$i', status: i == 0 ? 'joined' : 'invited')],
      maxParticipants: 25,
      startedAt: '2026-12-07T08:00:00.000Z',
      meetingId: meetingId,
      meetingCode: meetingId == null ? null : 'abc-defg-hij',
    );

void main() {
  group('cuộc gọi đến: nơi hiện và hành động thông báo', () {
    test('app đang hiện → màn cuộc gọi đến trong app; nền/tắt → thông báo cuộc gọi hệ thống', () {
      expect(callRingSurface(appVisible: true), CallRingSurface.inAppScreen);
      expect(callRingSurface(appVisible: false), CallRingSurface.systemNotification);
    });

    test('thân thông báo / màn toàn màn hình (ep_call_show) hiện màn đổ chuông, không tắt chuông', () {
      expect(callActionFromId(kCallActionShow), CallNotificationAction.show);
      final payload = const CallNotificationPayload(kind: 'incoming', callId: 'c1', caller: 'Bob').encode();
      final intent = CallLaunchIntent.fromNotification(payload, kCallActionShow)!;
      expect(intent.action, CallNotificationAction.show);
      expect(callLaunchStopsRinging(CallNotificationAction.show), isFalse);
      expect(callLaunchStopsRinging(CallNotificationAction.accept), isTrue);
      expect(callLaunchStopsRinging(CallNotificationAction.decline), isTrue);
      expect(callLaunchStopsRinging(CallNotificationAction.open), isTrue, reason: 'thông báo cũ: giữ hành vi xem trước rồi nhận');
    });
  });

  group('hướng dẫn quyền nhận cuộc gọi', () {
    List<CallSetupIssue> issues({
      bool notifications = true,
      int importance = 4,
      bool fullScreen = true,
      bool battery = true,
      String maker = 'samsung',
    }) =>
        callSetupIssues(
          notificationsEnabled: notifications,
          channelImportance: importance,
          canUseFullScreenIntent: fullScreen,
          ignoringBatteryOptimizations: battery,
          manufacturer: maker,
        );

    test('đủ quyền thì không có việc gì', () {
      expect(issues(), isEmpty);
      expect(issues(importance: -1), isEmpty, reason: 'kênh chưa tạo (chưa có cuộc gọi nào) không phải lỗi');
    });

    test('liệt kê đúng việc còn thiếu', () {
      expect(issues(notifications: false), [CallSetupIssue.notifications]);
      expect(issues(importance: 3), [CallSetupIssue.notifications], reason: 'kênh bị hạ xuống không nổi');
      expect(issues(fullScreen: false, battery: false), [CallSetupIssue.fullScreen, CallSetupIssue.battery]);
      expect(issues(maker: 'Xiaomi'), [CallSetupIssue.oemRestrictions]);
      expect(issues(maker: ' OPPO '), [CallSetupIssue.oemRestrictions]);
    });

    test('nhắc một lần cho mỗi việc', () {
      final now = [CallSetupIssue.fullScreen, CallSetupIssue.battery];
      expect(shouldPromptCallSetup(now, {}), isTrue);
      expect(shouldPromptCallSetup(now, {'fullScreen', 'battery'}), isFalse);
      expect(shouldPromptCallSetup(now, {'fullScreen'}), isTrue, reason: 'có việc mới thì nhắc lại');
      expect(shouldPromptCallSetup(const [], {}), isFalse);
    });

    test('hãng máy hay chặn chạy nền', () {
      expect(isRestrictiveOem('xiaomi'), isTrue);
      expect(isRestrictiveOem('vivo'), isTrue);
      expect(isRestrictiveOem('Google'), isFalse);
      expect(isRestrictiveOem(''), isFalse);
    });
  });

  group('loa ngoài', () {
    test('mặc định: video/nhóm/họp → loa ngoài, thoại 1-1 → loa trong', () {
      expect(callDefaultSpeakerOn(media: CallMedia.audio), isFalse);
      expect(callDefaultSpeakerOn(media: CallMedia.video), isTrue);
      expect(callDefaultSpeakerOn(media: CallMedia.audio, group: true), isTrue);
      expect(callDefaultSpeakerOn(media: CallMedia.audio, meeting: true), isTrue);
    });

    test('nhận ra cuộc gọi nhóm', () {
      expect(callIsGroup(call()), isFalse);
      expect(callIsGroup(call(people: 3)), isTrue);
      expect(callIsGroup(call(mode: 'room')), isTrue);
      expect(callIsGroup(call(meetingId: 'm1')), isTrue);
    });

    test('nhận ra tai nghe từ danh sách thiết bị phát (Android và iOS)', () {
      expect(connectedHeadset(const [CallAudioOutput(deviceId: 'speaker'), CallAudioOutput(deviceId: 'earpiece')]), CallHeadsetKind.none);
      expect(connectedHeadset(const [CallAudioOutput(deviceId: 'speaker'), CallAudioOutput(deviceId: 'wired-headset')]), CallHeadsetKind.wired);
      expect(
        connectedHeadset(const [CallAudioOutput(deviceId: 'wired-headset'), CallAudioOutput(deviceId: 'bluetooth')]),
        CallHeadsetKind.bluetooth,
      );
      expect(connectedHeadset(const [CallAudioOutput(deviceId: 'x-1', groupId: 'BluetoothHFP')]), CallHeadsetKind.bluetooth);
      expect(connectedHeadset(const [CallAudioOutput(deviceId: 'x-2', groupId: 'Headphones')]), CallHeadsetKind.wired);
      expect(connectedHeadset(const [CallAudioOutput(deviceId: 'Speaker', groupId: 'Speaker')]), CallHeadsetKind.none);
    });

    test('đường âm thanh và nhãn nút: tai nghe được ưu tiên', () {
      expect(callAudioRoute(speakerOn: true, headset: CallHeadsetKind.none), CallAudioRoute.speaker);
      expect(callAudioRoute(speakerOn: false, headset: CallHeadsetKind.none), CallAudioRoute.earpiece);
      expect(callAudioRoute(speakerOn: true, headset: CallHeadsetKind.wired), CallAudioRoute.wiredHeadset);
      expect(callAudioRoute(speakerOn: false, headset: CallHeadsetKind.bluetooth), CallAudioRoute.bluetooth);
      expect(callSpeakerButtonLabel(CallAudioRoute.speaker), contains('Loa ngoài đang bật'));
      expect(callSpeakerButtonLabel(CallAudioRoute.earpiece), contains('bật loa ngoài'));
      expect(callSpeakerButtonLabel(CallAudioRoute.bluetooth), contains('Bluetooth'));
    });
  });
}
