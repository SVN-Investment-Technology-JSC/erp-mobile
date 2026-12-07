import 'dart:convert';
import 'dart:io';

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
      String maker = 'Google',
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
      expect(callSpeakerButtonLabelKey(CallAudioRoute.speaker), 'call.audio.button.speaker');
      expect(callSpeakerButtonLabelKey(CallAudioRoute.off), 'call.audio.button.off');
    });
  });

  group('menu Loa: tuỳ chọn theo thiết bị và trạng thái', () {
    test('không tai nghe: Loa trong, Loa ngoài, Tắt loa', () {
      expect(callAudioOptions(headset: CallHeadsetKind.none), [CallAudioRoute.earpiece, CallAudioRoute.speaker, CallAudioRoute.off]);
    });

    test('có tai nghe có dây / Bluetooth thì thêm mục tương ứng, Tắt loa luôn ở cuối', () {
      expect(callAudioOptions(headset: CallHeadsetKind.wired),
          [CallAudioRoute.earpiece, CallAudioRoute.speaker, CallAudioRoute.wiredHeadset, CallAudioRoute.off]);
      expect(callAudioOptions(headset: CallHeadsetKind.bluetooth),
          [CallAudioRoute.earpiece, CallAudioRoute.speaker, CallAudioRoute.bluetooth, CallAudioRoute.off]);
    });

    test('mặc định giữ nguyên: thoại 1-1 loa trong, video/nhóm/họp loa ngoài, tai nghe ưu tiên', () {
      expect(callDefaultSpeakerOn(media: CallMedia.audio), isFalse);
      expect(callDefaultSpeakerOn(media: CallMedia.video), isTrue);
      expect(callDefaultSpeakerOn(media: CallMedia.audio, group: true), isTrue);
      expect(callDefaultSpeakerOn(media: CallMedia.audio, meeting: true), isTrue);
      expect(resolveCallAudioRoute(speakerOn: true, headset: CallHeadsetKind.wired), CallAudioRoute.wiredHeadset);
      expect(resolveCallAudioRoute(speakerOn: false, headset: CallHeadsetKind.none), CallAudioRoute.earpiece);
    });

    test('chọn tay thắng mặc định; tắt loa thắng tất cả; chọn tai nghe đã rút thì về mặc định', () {
      expect(resolveCallAudioRoute(speakerOn: false, headset: CallHeadsetKind.wired, pick: CallAudioRoute.speaker), CallAudioRoute.speaker);
      expect(resolveCallAudioRoute(speakerOn: true, headset: CallHeadsetKind.none, pick: CallAudioRoute.earpiece), CallAudioRoute.earpiece);
      expect(resolveCallAudioRoute(speakerOn: true, headset: CallHeadsetKind.none, pick: CallAudioRoute.speaker, muted: true), CallAudioRoute.off);
      expect(resolveCallAudioRoute(speakerOn: false, headset: CallHeadsetKind.bluetooth, pick: CallAudioRoute.bluetooth), CallAudioRoute.bluetooth);
      expect(resolveCallAudioRoute(speakerOn: true, headset: CallHeadsetKind.none, pick: CallAudioRoute.wiredHeadset), CallAudioRoute.speaker);
    });

    test('chọn Tắt loa chỉ tắt tiếng, giữ lựa chọn cũ; chọn loa khác thì bật tiếng lại', () {
      final muted = applyCallAudioRoute(CallAudioRoute.off, speakerOn: true, pick: CallAudioRoute.speaker);
      expect(muted.muted, isTrue);
      expect(muted.speakerOn, isTrue);
      expect(muted.pick, CallAudioRoute.speaker);
      final back = applyCallAudioRoute(CallAudioRoute.earpiece, speakerOn: muted.speakerOn, pick: muted.pick);
      expect(back.muted, isFalse);
      expect(back.speakerOn, isFalse);
      expect(back.pick, CallAudioRoute.earpiece);
      final spk = applyCallAudioRoute(CallAudioRoute.speaker, speakerOn: false, pick: null);
      expect(spk.speakerOn, isTrue);
      expect(spk.pick, CallAudioRoute.speaker);
    });

    test('khoá i18n có đủ ở vi và en', () {
      final vi = jsonDecode(File('assets/translations/vi.json').readAsStringSync()) as Map<String, dynamic>;
      final en = jsonDecode(File('assets/translations/en.json').readAsStringSync()) as Map<String, dynamic>;
      for (final route in CallAudioRoute.values) {
        for (final key in [callAudioRouteLabelKey(route), callSpeakerButtonLabelKey(route)]) {
          expect(vi.containsKey(key), isTrue, reason: 'vi thiếu $key');
          expect(en.containsKey(key), isTrue, reason: 'en thiếu $key');
        }
      }
      expect(vi['call.audio.off'], 'Tắt loa');
      expect(vi['call.audio.earpiece'], 'Loa trong');
      expect(vi['call.audio.speaker'], 'Loa ngoài');
    });
  });
}
