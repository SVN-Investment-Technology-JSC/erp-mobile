import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/call/domain/call_models.dart';
import 'package:power_quality_analysis/features/call/domain/call_push_logic.dart';

final DateTime now = DateTime.utc(2026, 12, 5, 10, 0, 0);

Map<String, dynamic> incomingData({Map<String, dynamic> override = const {}, List<String> remove = const []}) {
  final data = <String, dynamic>{
    'type': 'call.incoming',
    'callId': 'call-1',
    'conversationId': 'conv-1',
    'media': 'video',
    'fromUserId': 'u-bob',
    'fromName': 'Nguyễn Văn Bob',
    'groupName': '',
    'participantCount': '2',
    'ringTimeoutMs': '45000',
    'expiresAt': now.add(const Duration(seconds: 40)).toIso8601String(),
    'deepLink': '/chat/conv-1',
    'ringOn': 'all',
    ...override,
  };
  for (final key in remove) {
    data.remove(key);
  }
  return data;
}

void main() {
  group('đọc gói call.incoming', () {
    test('gói hợp lệ: đọc đủ trường', () {
      final p = CallPushIncoming.tryParse(incomingData())!;
      expect(p.callId, 'call-1');
      expect(p.conversationId, 'conv-1');
      expect(p.media, CallMedia.video);
      expect(p.fromUserId, 'u-bob');
      expect(p.fromName, 'Nguyễn Văn Bob');
      expect(p.groupName, '');
      expect(p.participantCount, 2);
      expect(p.ringTimeout, const Duration(seconds: 45));
      expect(p.expiresAt, now.add(const Duration(seconds: 40)));
      expect(p.deepLink, '/chat/conv-1');
      expect(p.isGroup, isFalse);
      expect(p.title, 'Nguyễn Văn Bob đang gọi');
      expect(p.body, 'Cuộc gọi video đến');
    });

    test('cuộc thoại và cuộc nhóm: nội dung thông báo', () {
      final voice = CallPushIncoming.tryParse(incomingData(override: {'media': 'audio'}))!;
      expect(voice.body, 'Cuộc gọi thoại đến');
      final named = CallPushIncoming.tryParse(incomingData(override: {'groupName': 'Phòng Kỹ thuật', 'participantCount': '6'}))!;
      expect(named.isGroup, isTrue);
      expect(named.body, 'Cuộc gọi video đến · nhóm Phòng Kỹ thuật');
      final unnamed = CallPushIncoming.tryParse(incomingData(override: {'participantCount': '5'}))!;
      expect(unnamed.body, 'Cuộc gọi video đến · nhóm 5 người');
    });

    test('thiếu tên người gọi: dùng chữ trung tính', () {
      final p = CallPushIncoming.tryParse(incomingData(override: {'fromName': '  '}))!;
      expect(p.title, 'Có người đang gọi');
    });

    test('không phải call.incoming hoặc thiếu callId thì bỏ', () {
      expect(CallPushIncoming.tryParse(null), isNull);
      expect(CallPushIncoming.tryParse(incomingData(override: {'type': 'chat.message'})), isNull);
      expect(CallPushIncoming.tryParse(incomingData(override: {'type': 'call.cancelled'})), isNull);
      expect(CallPushIncoming.tryParse(incomingData(remove: ['type'])), isNull);
      expect(CallPushIncoming.tryParse(incomingData(remove: ['callId'])), isNull);
      expect(CallPushIncoming.tryParse(incomingData(override: {'callId': '   '})), isNull);
    });

    test('giá trị lạ: media lạ thành thoại, số hỏng thành mặc định, trường thừa bị bỏ qua', () {
      final p = CallPushIncoming.tryParse(incomingData(override: {
        'media': 'hologram',
        'participantCount': 'nhiều',
        'ringTimeoutMs': 'abc',
        'ringOn': 'desktop',
        'extra': {'a': 1},
      }))!;
      expect(p.media, CallMedia.audio);
      expect(p.participantCount, 0);
      expect(p.ringTimeout, kCallRingTimeout);
    });

    test('ringTimeoutMs bị kẹp trong khoảng an toàn', () {
      expect(CallPushIncoming.tryParse(incomingData(override: {'ringTimeoutMs': '0'}))!.ringTimeout, kCallRingTimeout);
      expect(CallPushIncoming.tryParse(incomingData(override: {'ringTimeoutMs': '-5'}))!.ringTimeout, kCallRingTimeout);
      expect(CallPushIncoming.tryParse(incomingData(override: {'ringTimeoutMs': '5'}))!.ringTimeout, const Duration(seconds: 1));
      expect(CallPushIncoming.tryParse(incomingData(override: {'ringTimeoutMs': '9999999'}))!.ringTimeout, kCallPushMaxRing);
      expect(CallPushIncoming.tryParse(incomingData(override: {'participantCount': '-3'}))!.participantCount, 0);
    });

    test('giá trị số dạng số (không phải chuỗi) vẫn đọc được', () {
      final p = CallPushIncoming.tryParse(incomingData(override: {'ringTimeoutMs': 30000, 'participantCount': 4}))!;
      expect(p.ringTimeout, const Duration(seconds: 30));
      expect(p.participantCount, 4);
    });

    test('thiếu hoặc hỏng expiresAt: dùng giờ FCM gửi + thời gian chuông; không có cả hai thì bỏ gói', () {
      final sent = now.subtract(const Duration(seconds: 10));
      final fromSent = CallPushIncoming.tryParse(incomingData(remove: ['expiresAt']), sentAt: sent)!;
      expect(fromSent.expiresAt, sent.add(const Duration(seconds: 45)));
      final broken = CallPushIncoming.tryParse(incomingData(override: {'expiresAt': 'hôm qua'}), sentAt: sent)!;
      expect(broken.expiresAt, sent.add(const Duration(seconds: 45)));
      expect(CallPushIncoming.tryParse(incomingData(remove: ['expiresAt'])), isNull);
      expect(CallPushIncoming.tryParse(incomingData(override: {'expiresAt': ''})), isNull);
    });

    test('expiresAt có múi giờ khác vẫn quy về UTC', () {
      final p = CallPushIncoming.tryParse(incomingData(override: {'expiresAt': '2026-12-05T17:00:40+07:00'}))!;
      expect(p.expiresAt, DateTime.utc(2026, 12, 5, 10, 0, 40));
      expect(p.expiresAt.isUtc, isTrue);
    });
  });

  group('hạn và thời gian chuông', () {
    test('quá hạn đúng tại expiresAt', () {
      final p = CallPushIncoming.tryParse(incomingData())!;
      expect(p.isExpired(now), isFalse);
      expect(p.isExpired(p.expiresAt.subtract(const Duration(milliseconds: 1))), isFalse);
      expect(p.isExpired(p.expiresAt), isTrue);
      expect(p.isExpired(p.expiresAt.add(const Duration(hours: 3))), isTrue);
    });

    test('chuông = nhỏ hơn giữa ringTimeoutMs và thời gian còn tới expiresAt, không âm, không quá tối đa', () {
      final p = CallPushIncoming.tryParse(incomingData())!;
      expect(p.ringFor(now), const Duration(seconds: 40), reason: 'còn 40s tới hạn < 45s chuông');
      expect(p.ringFor(now.subtract(const Duration(seconds: 20))), const Duration(seconds: 45), reason: '60s tới hạn > 45s chuông');
      expect(p.ringFor(now.add(const Duration(minutes: 1))), Duration.zero);
      final long = CallPushIncoming.tryParse(incomingData(override: {
        'ringTimeoutMs': '80000',
        'expiresAt': now.add(const Duration(hours: 1)).toIso8601String(),
      }))!;
      expect(long.ringFor(now), const Duration(seconds: 80));
      final capped = CallPushIncoming.tryParse(incomingData(override: {
        'ringTimeoutMs': '999999',
        'expiresAt': now.add(const Duration(hours: 1)).toIso8601String(),
      }))!;
      expect(capped.ringFor(now), kCallPushMaxRing);
    });
  });

  group('gói call.cancelled', () {
    test('đọc callId, lý do, handledBy', () {
      final c = CallPushCancel.tryParse({'type': 'call.cancelled', 'callId': 'call-1', 'reason': 'declined', 'handledBy': 'self'})!;
      expect(c.callId, 'call-1');
      expect(c.reason, 'declined');
      expect(c.handledBySelf, isTrue);
      final plain = CallPushCancel.tryParse({'type': 'call.cancelled', 'callId': 'call-2'})!;
      expect(plain.handledBySelf, isFalse);
      expect(plain.reason, '');
      expect(CallPushCancel.tryParse({'type': 'call.cancelled', 'callId': 'c', 'handledBy': 'other'})!.handledBySelf, isFalse);
    });

    test('thiếu callId / sai type / null thì bỏ', () {
      expect(CallPushCancel.tryParse(null), isNull);
      expect(CallPushCancel.tryParse({'type': 'call.cancelled'}), isNull);
      expect(CallPushCancel.tryParse({'type': 'call.cancelled', 'callId': ''}), isNull);
      expect(CallPushCancel.tryParse({'type': 'call.incoming', 'callId': 'x'}), isNull);
    });

    test('phân loại gói', () {
      expect(classifyCallPush({'type': 'call.incoming'}), CallPushKind.incoming);
      expect(classifyCallPush({'type': ' call.cancelled '}), CallPushKind.cancelled);
      expect(classifyCallPush({'type': 'chat.message'}), CallPushKind.other);
      expect(classifyCallPush({'eventType': 'call.incoming'}), CallPushKind.other);
      expect(classifyCallPush({}), CallPushKind.other);
      expect(classifyCallPush(null), CallPushKind.other);
    });
  });

  group('quyết định đổ chuông', () {
    CallPushIncoming parse([Map<String, dynamic>? o]) => CallPushIncoming.tryParse(incomingData(override: o ?? const {}))!;

    test('gói mới, rảnh: đổ chuông', () {
      expect(decideIncoming(parse(), CallPushState.empty, now), CallPushVerdict.ring);
    });

    test('gói hỏng: invalid', () {
      expect(decideIncoming(null, CallPushState.empty, now), CallPushVerdict.invalid);
    });

    test('quá hạn: expired (ưu tiên hơn mọi điều kiện khác)', () {
      final late = now.add(const Duration(minutes: 5));
      final state = CallPushState.empty.markSeen('call-1', now);
      expect(decideIncoming(parse(), state, late), CallPushVerdict.expired);
    });

    test('trùng callId đã xử lý: duplicate; cuộc khác thì vẫn đổ chuông', () {
      final state = CallPushState.empty.markSeen('call-1', now);
      expect(decideIncoming(parse(), state, now), CallPushVerdict.duplicate);
      expect(decideIncoming(parse({'callId': 'call-2'}), state, now), CallPushVerdict.ring);
    });

    test('đã báo huỷ trước khi gói đến (sai thứ tự): cancelled', () {
      final state = CallPushState.empty.markCancelled('call-1', now);
      expect(decideIncoming(parse(), state, now), CallPushVerdict.cancelled);
    });

    test('đang trong cuộc gọi khác: busy; cùng cuộc thì không phải busy', () {
      final active = CallPushState.empty.setActive('call-9', now);
      expect(decideIncoming(parse(), active, now), CallPushVerdict.busy);
      final same = CallPushState.empty.setActive('call-1', now);
      expect(decideIncoming(parse(), same, now), CallPushVerdict.ring);
    });

    test('cờ đang gọi bị bỏ quên quá lâu: coi như hết', () {
      final active = CallPushState.empty.setActive('call-9', now.subtract(kCallPushActiveStale + const Duration(minutes: 1)));
      expect(decideIncoming(parse(), active, now), CallPushVerdict.ring);
    });

    test('đang đổ chuông cuộc khác: busy; chuông cũ đã hết hạn thì không', () {
      final ringing = CallPushState.empty.startRinging('call-9', now.add(const Duration(seconds: 30)));
      expect(decideIncoming(parse(), ringing, now), CallPushVerdict.busy);
      final stale = CallPushState.empty.startRinging('call-9', now.subtract(const Duration(seconds: 1)));
      expect(decideIncoming(parse(), stale, now), CallPushVerdict.ring);
    });

    test('huỷ: chỉ tắt thông báo khi đang đổ chuông đúng cuộc đó', () {
      final cancel = CallPushCancel.tryParse({'type': 'call.cancelled', 'callId': 'call-1'})!;
      expect(decideCancel(cancel, CallPushState.empty).dismissNotification, isFalse);
      final other = CallPushState.empty.startRinging('call-2', now.add(const Duration(seconds: 30)));
      expect(decideCancel(cancel, other).dismissNotification, isFalse);
      final same = CallPushState.empty.startRinging('call-1', now.add(const Duration(seconds: 30)));
      expect(decideCancel(cancel, same).dismissNotification, isTrue);
    });
  });

  group('bộ nhớ chung giữa các isolate', () {
    test('ghi và đọc lại đủ trường', () {
      final state = CallPushState.empty
          .markSeen('a', now)
          .markCancelled('b', now)
          .startRinging('c', now.add(const Duration(seconds: 30)))
          .setActive('d', now)
          .addPendingDecline('e', now.add(const Duration(seconds: 50)));
      final back = CallPushState.fromJsonString(state.toJsonString());
      expect(back.seen.keys, containsAll(['a', 'b']));
      expect(back.cancelled.keys, ['b']);
      expect(back.ringingCallId, 'c');
      expect(back.ringingUntilMs, now.add(const Duration(seconds: 30)).millisecondsSinceEpoch);
      expect(back.activeCallId, 'd');
      expect(back.pendingDeclines.keys, ['e']);
    });

    test('dữ liệu hỏng hoặc lạ thì thành trạng thái trống, không ném lỗi', () {
      for (final raw in [null, '', 'không phải json', '[1,2]', '{"seen": 5}', '{"ringing": "x", "active": []}', '{"seen": {"a": "xyz", "": 3}}']) {
        final s = CallPushState.fromJsonString(raw);
        expect(s.seen, isEmpty, reason: '$raw');
        expect(s.ringingCallId, isNull);
        expect(s.activeCallId, isNull);
      }
    });

    test('dọn dấu vết cũ, giữ dấu vết mới', () {
      final old = now.subtract(kCallPushSeenKeep + const Duration(minutes: 1));
      final state = CallPushState.empty.markSeen('cu', old).markCancelled('cu2', old).markSeen('moi', now);
      final pruned = state.prune(now);
      expect(pruned.seen.keys, ['moi']);
      expect(pruned.cancelled, isEmpty);
    });

    test('dọn chuông hết hạn, cờ gọi bỏ quên, từ chối quá hạn', () {
      final state = CallPushState.empty
          .startRinging('x', now.subtract(const Duration(seconds: 1)))
          .setActive('y', now.subtract(kCallPushActiveStale + const Duration(seconds: 1)))
          .addPendingDecline('z', now.subtract(const Duration(seconds: 1)))
          .addPendingDecline('w', now.add(const Duration(seconds: 20)));
      final pruned = state.prune(now);
      expect(pruned.ringingCallId, isNull);
      expect(pruned.activeCallId, isNull);
      expect(pruned.pendingDeclines.keys, ['w']);
      expect(pruned.duePendingDeclines(now), ['w']);
    });

    test('dừng chuông đúng cuộc; bỏ lệnh từ chối', () {
      final s = CallPushState.empty.startRinging('a', now.add(const Duration(seconds: 5)));
      expect(s.stopRinging('b').ringingCallId, 'a');
      expect(s.stopRinging('a').ringingCallId, isNull);
      expect(s.stopRinging().ringingCallId, isNull);
      final d = CallPushState.empty.addPendingDecline('a', now.add(const Duration(seconds: 5)));
      expect(d.removePendingDecline('a').pendingDeclines, isEmpty);
      expect(d.removePendingDecline('khac').pendingDeclines.keys, ['a']);
    });
  });

  group('hành động trên thông báo', () {
    test('id nút → hành động', () {
      expect(callActionFromId('ep_call_accept'), CallNotificationAction.accept);
      expect(callActionFromId('ep_call_decline'), CallNotificationAction.decline);
      expect(callActionFromId(null), CallNotificationAction.open);
      expect(callActionFromId(''), CallNotificationAction.open);
      expect(callActionFromId('nut_la'), CallNotificationAction.open);
    });

    test('payload thông báo ghi/đọc lại và chịu được dữ liệu hỏng', () {
      final payload = CallNotificationPayload(
        kind: 'incoming',
        callId: 'call-1',
        caller: 'Bob',
        media: CallMedia.video,
        expiresAtMs: 1234567,
        conversationId: 'conv-1',
      ).encode();
      expect(payload, contains('"type":"ep.call"'), reason: 'MainActivity nhận diện chuỗi này để bật hiện trên màn hình khoá');
      expect(payload, contains('"kind":"incoming"'));
      final back = CallNotificationPayload.tryParse(payload)!;
      expect(back.callId, 'call-1');
      expect(back.caller, 'Bob');
      expect(back.media, CallMedia.video);
      expect(back.expiresAtMs, 1234567);
      expect(back.conversationId, 'conv-1');
      expect(CallNotificationPayload.tryParse(null), isNull);
      expect(CallNotificationPayload.tryParse(''), isNull);
      expect(CallNotificationPayload.tryParse('{"type":"chat"}'), isNull);
      expect(CallNotificationPayload.tryParse('xyz'), isNull);
      expect(CallNotificationPayload.tryParse(jsonEncode([1])), isNull);
    });

    test('ý định mở từ thông báo cục bộ: nhận/từ chối/mở; thông báo đang trong cuộc gọi không tính', () {
      String payload(String kind) => CallNotificationPayload(kind: kind, callId: 'c1', caller: 'Bob', expiresAtMs: 5000).encode();
      final accept = CallLaunchIntent.fromNotification(payload('incoming'), 'ep_call_accept')!;
      expect(accept.action, CallNotificationAction.accept);
      expect(accept.callId, 'c1');
      expect(accept.caller, 'Bob');
      expect(CallLaunchIntent.fromNotification(payload('incoming'), 'ep_call_decline')!.action, CallNotificationAction.decline);
      expect(CallLaunchIntent.fromNotification(payload('incoming'), null)!.action, CallNotificationAction.open);
      expect(CallLaunchIntent.fromNotification(payload('ongoing'), null), isNull);
      expect(CallLaunchIntent.fromNotification('{"type":"chat"}', null), isNull);
      expect(CallLaunchIntent.fromNotification(null, null), isNull);
      expect(CallLaunchIntent.fromNotification(CallNotificationPayload(kind: 'incoming', callId: '').encode(), null), isNull);
    });

    test('ý định từ gói push (iOS alert thường): luôn là mở màn nhận cuộc gọi', () {
      final intent = CallLaunchIntent.fromPushData(incomingData(), sentAt: now)!;
      expect(intent.callId, 'call-1');
      expect(intent.action, CallNotificationAction.open);
      expect(intent.caller, 'Nguyễn Văn Bob');
      expect(intent.isExpired(now), isFalse);
      expect(intent.isExpired(now.add(const Duration(minutes: 1))), isTrue);
      expect(CallLaunchIntent.fromPushData({'type': 'chat.message'}), isNull);
      expect(CallLaunchIntent(callId: 'x', action: CallNotificationAction.open).isExpired(now), isFalse, reason: 'không có hạn thì không coi là quá hạn');
    });
  });
}
