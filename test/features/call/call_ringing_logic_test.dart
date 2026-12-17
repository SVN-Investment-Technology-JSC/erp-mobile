import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/call/domain/call_models.dart';
import 'package:power_quality_analysis/features/call/domain/call_ringing_logic.dart';

const me = 'u-me';

Map<String, dynamic> item({
  String callId = 'c1',
  String initiator = 'u-bob',
  String mine = 'invited',
  String status = 'ringing',
  int ms = 30000,
  String startedAt = '2026-12-05T10:00:00.000Z',
  String ringOn = 'all',
}) =>
    {
      'call': {
        'callId': callId,
        'conversationId': 'conv',
        'media': 'video',
        'initiatorId': initiator,
        'hostId': initiator,
        'mode': 'pair',
        'status': status,
        'participants': [
          {'userId': initiator, 'status': 'joined'},
          {'userId': me, 'status': mine},
        ],
        'maxParticipants': 50,
        'startedAt': startedAt,
      },
      'ringTimeoutMs': ms,
      'ringOn': ringOn,
    };

void main() {
  group('parseRingingResponse', () {
    test('đọc items; dữ liệu lạ hoặc thiếu thì rỗng', () {
      final list = parseRingingResponse({'items': [item(), item(callId: 'c2', ringOn: 'desktop')]});
      expect(list.map((e) => e.call.callId), ['c1', 'c2']);
      expect(list.first.ringTimeout, const Duration(seconds: 30));
      expect(list.last.ringOn, 'desktop');
      expect(parseRingingResponse(null), isEmpty);
      expect(parseRingingResponse('x'), isEmpty);
      expect(parseRingingResponse({'items': 'x'}), isEmpty);
      expect(parseRingingResponse({'items': [<String, dynamic>{}, 3, item()]}).length, 1);
    });
  });

  group('pickRingingCall', () {
    List<CallIncoming> parse(List<Map<String, dynamic>> items) => parseRingingResponse({'items': items});

    test('chọn cuộc hợp lệ; nhiều cuộc thì lấy cuộc bắt đầu sau cùng', () {
      final picked = pickRingingCall(
        parse([item(callId: 'old'), item(callId: 'new', startedAt: '2026-12-05T10:00:20.000Z')]),
        me: me,
      );
      expect(picked?.call.callId, 'new');
    });

    test('bỏ cuộc đã kết thúc, do mình gọi, mình không còn được mời, chuông gần hết', () {
      expect(pickRingingCall(parse([item(status: 'ended')]), me: me), isNull);
      expect(pickRingingCall(parse([item(initiator: me)]), me: me), isNull);
      expect(pickRingingCall(parse([item(mine: 'declined')]), me: me), isNull);
      expect(pickRingingCall(parse([item(mine: 'joined')]), me: me), isNull);
      expect(pickRingingCall(parse([item(ms: 1500)]), me: me), isNull);
      expect(pickRingingCall(parse([item(ms: 2000)]), me: me)?.call.callId, 'c1');
    });

    test('so id không phân biệt hoa thường', () {
      expect(pickRingingCall(parse([item()]), me: me.toUpperCase())?.call.callId, 'c1');
    });

    test('chống trùng: cuộc nằm trong skip bị bỏ, cuộc khác vẫn được chọn', () {
      final items = parse([item(callId: 'a', startedAt: '2026-12-05T10:00:30.000Z'), item(callId: 'b')]);
      expect(pickRingingCall(items, me: me, skip: {'a'})?.call.callId, 'b');
      expect(pickRingingCall(items, me: me, skip: {'a', 'b'}), isNull);
    });

    test('danh sách rỗng', () {
      expect(pickRingingCall(const [], me: me), isNull);
    });
  });

  group('shouldPollRinging', () {
    final now = DateTime.utc(2026, 12, 5, 10);
    test('chỉ hỏi khi rảnh, chưa có hộp, không có yêu cầu đang bay', () {
      expect(shouldPollRinging(idle: true, hasIncoming: false, inFlight: false, now: now, lastAt: null), isTrue);
      expect(shouldPollRinging(idle: false, hasIncoming: false, inFlight: false, now: now, lastAt: null), isFalse);
      expect(shouldPollRinging(idle: true, hasIncoming: true, inFlight: false, now: now, lastAt: null), isFalse);
      expect(shouldPollRinging(idle: true, hasIncoming: false, inFlight: true, now: now, lastAt: null), isFalse);
    });

    test('không dồn dập: hai lần cách nhau ít nhất 2 giây', () {
      expect(
          shouldPollRinging(
              idle: true, hasIncoming: false, inFlight: false, now: now, lastAt: now.subtract(const Duration(seconds: 1))),
          isFalse);
      expect(
          shouldPollRinging(
              idle: true, hasIncoming: false, inFlight: false, now: now, lastAt: now.subtract(const Duration(seconds: 2))),
          isTrue);
    });
  });

  group('CallMissedPush', () {
    Map<String, dynamic> data() => {
          'type': 'call.missed',
          'callId': 'c9',
          'conversationId': 'conv-1',
          'fromUserId': 'u-bob',
          'fromName': 'Bob',
          'media': 'video',
          'deepLink': '/chat/conv-1',
          'webLink': '/dashboard#chat/conv-1',
        };

    test('đọc gói hợp lệ', () {
      final m = CallMissedPush.tryParse(data())!;
      expect(m.callId, 'c9');
      expect(m.conversationId, 'conv-1');
      expect(m.fromName, 'Bob');
      expect(m.media, CallMedia.video);
      expect(m.deepLink, '/chat/conv-1');
    });

    test('sai loại hoặc thiếu callId thì null', () {
      expect(CallMissedPush.tryParse({...data(), 'type': 'call.incoming'}), isNull);
      expect(CallMissedPush.tryParse({...data(), 'callId': ' '}), isNull);
      expect(CallMissedPush.tryParse(null), isNull);
      expect(CallMissedPush.isMissedPush(data()), isTrue);
      expect(CallMissedPush.isMissedPush({'type': 'chat.message'}), isFalse);
    });

    test('media lạ thì là thoại', () {
      expect(CallMissedPush.tryParse({...data(), 'media': 'x'})!.media, CallMedia.audio);
    });
  });
}
