import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/call/domain/call_card_logic.dart';
import 'package:power_quality_analysis/features/call/domain/call_models.dart';
import 'package:power_quality_analysis/features/chat/data/models/chat_models.dart';

const me = 'u-me';
const bob = 'u-bob';
const carol = 'u-carol';

Map<String, dynamic> call({
  String media = 'video',
  String mode = 'pair',
  String initiator = me,
  String? endReason,
  String? answeredAt,
  int duration = 0,
  Map<String, String>? people,
}) =>
    {
      'callId': 'c1',
      'media': media,
      'mode': mode,
      'initiatorId': initiator,
      'startedAt': '2026-12-05T10:00:00.000Z',
      'answeredAt': answeredAt,
      'endedAt': '2026-12-05T10:02:10.000Z',
      'durationSeconds': duration,
      'endReason': ?endReason,
      'participants': [
        for (final e in (people ?? {initiator: 'joined', initiator == me ? bob : me: 'invited'}).entries)
          {'userId': e.key, 'status': e.value},
      ],
    };

CallCardInfo parse(Map<String, dynamic> raw) => CallCardInfo.tryParse(raw)!;

/// Dịch bằng chính vi.json để kiểm cả khoá lẫn câu chữ hiển thị.
final Map<String, dynamic> vi = jsonDecode(File('assets/translations/vi.json').readAsStringSync()) as Map<String, dynamic>;
final Map<String, dynamic> en = jsonDecode(File('assets/translations/en.json').readAsStringSync()) as Map<String, dynamic>;

String tr(CallCardText t, [Map<String, dynamic>? bundle]) {
  var text = (bundle ?? vi)[t.key]?.toString() ?? '<<${t.key}>>';
  t.args.forEach((k, v) => text = text.replaceAll('{$k}', '$v'));
  return text;
}

String duration(int seconds, [Map<String, dynamic>? bundle]) =>
    formatCallCardDuration(seconds, (key, args) => tr(CallCardText(key, args), bundle));

({String title, String sub}) render(Map<String, dynamic> raw, String viewer) {
  final info = parse(raw);
  final v = buildCallCardView(info, viewer);
  return (title: tr(v.title), sub: v.durationSeconds != null ? duration(v.durationSeconds!) : tr(v.subtitle));
}

void main() {
  group('thời lượng chữ', () {
    test('giây, phút, giờ; bỏ phần bằng 0', () {
      expect(duration(0), '0 giây');
      expect(duration(45), '45 giây');
      expect(duration(60), '1 phút');
      expect(duration(125), '2 phút 5 giây');
      expect(duration(3600), '1 giờ');
      expect(duration(3723), '1 giờ 2 phút 3 giây');
      expect(duration(-5), '0 giây');
    });
    test('tiếng Anh', () => expect(duration(125, en), '2 min 5 sec'));
  });

  group('đọc khối call dung sai', () {
    test('thiếu callId hoặc media sai → null (rơi về bong bóng chữ)', () {
      expect(CallCardInfo.tryParse(null), isNull);
      expect(CallCardInfo.tryParse('x'), isNull);
      expect(CallCardInfo.tryParse({'media': 'video'}), isNull);
      expect(CallCardInfo.tryParse({'callId': 'c', 'media': 'hologram'}), isNull);
      expect(CallCardInfo.tryParse({'callId': 'c'}), isNull);
    });

    test('chỉ có callId + media vẫn đọc được; thiếu người gọi lấy người gửi tin', () {
      final info = CallCardInfo.tryParse({'callId': 'c', 'media': 'audio'}, fallbackInitiatorId: bob)!;
      expect(info.initiatorId, bob);
      expect(info.participants, isEmpty);
      expect(info.mode, 'pair');
      expect(info.durationSeconds, 0);
      expect(info.startedAt, isNull);
      expect(info.media, CallMedia.audio);
    });

    test('mốc giờ hỏng / người tham gia hỏng bị bỏ qua, không ném', () {
      final info = CallCardInfo.tryParse({
        'callId': 'c',
        'media': 'video',
        'startedAt': 'không phải giờ',
        'durationSeconds': 'x',
        'participants': [1, {'status': 'joined'}, {'userId': bob}],
      })!;
      expect(info.startedAt, isNull);
      expect(info.durationSeconds, 0);
      expect(info.participants.map((p) => p.userId), [bob]);
      expect(info.participants.single.status, 'invited');
    });

    test('thời lượng thiếu thì lấy endedAt - answeredAt', () {
      final info = parse(call(answeredAt: '2026-12-05T10:00:05.000Z'));
      expect(info.talkSeconds, 125);
      expect(parse(call(answeredAt: '2026-12-05T10:00:05.000Z', duration: 30)).talkSeconds, 30);
    });

    test('ChatMessage.fromJson giữ khối call và kind', () {
      final m = ChatMessage.fromJson({
        'id': 'm1',
        'conversationId': 'conv',
        'senderId': me,
        'kind': 'call',
        'body': 'Cuộc gọi video đi',
        'call': call(),
        'createdAt': '2026-12-05T10:02:10.000Z',
        'updatedAt': '2026-12-05T10:02:10.000Z',
      });
      expect(m.kind, 'call');
      expect(m.call?['callId'], 'c1');
      expect(CallCardInfo.tryParse(m.call, fallbackInitiatorId: m.senderId), isNotNull);
      final plain = ChatMessage.fromJson({'id': 'm2', 'conversationId': 'c', 'senderId': me, 'body': 'xin chào'});
      expect(plain.call, isNull);
    });

    test('ChatMessagePreview.fromJson đọc call', () {
      final p = ChatMessagePreview.fromJson({'id': 'm', 'senderId': me, 'kind': 'call', 'excerpt': 'Cuộc gọi', 'call': call()});
      expect(p.call?['media'], 'video');
    });
  });

  group('thẻ cho người gọi', () {
    test('có người nhận: "Cuộc gọi video đi" + thời lượng', () {
      final r = render(call(answeredAt: '2026-12-05T10:00:05.000Z', duration: 125, people: {me: 'left', bob: 'left'}), me);
      expect(r.title, 'Cuộc gọi video đi');
      expect(r.sub, '2 phút 5 giây');
      expect(render(call(media: 'audio', duration: 59, people: {me: 'left', bob: 'joined'}), me).title, 'Cuộc gọi thoại đi');
    });

    test('nhận ra "có người nhận" từ trạng thái người tham gia dù thiếu answeredAt', () {
      expect(callCardOutcome(parse(call(people: {me: 'left', bob: 'left'})), me), CallCardOutcome.outgoingAnswered);
    });

    test('tự huỷ khi chưa ai nhận: "Bạn đã hủy" + loại cuộc gọi', () {
      final r = render(call(endReason: 'cancelled'), me);
      expect(r.title, 'Bạn đã hủy');
      expect(r.sub, 'Cuộc gọi video');
      expect(render(call(media: 'audio', endReason: 'cancelled'), me).sub, 'Cuộc gọi thoại');
    });

    test('hết chuông không ai nghe', () {
      final r = render(call(endReason: 'timeout', people: {me: 'joined', bob: 'missed'}), me);
      expect(r.title, 'Không trả lời');
      expect(r.sub, 'Cuộc gọi video');
    });

    test('mọi người từ chối / bận', () {
      expect(render(call(endReason: 'declined', people: {me: 'joined', bob: 'declined'}), me).title, 'Người nhận đã từ chối');
      expect(render(call(endReason: 'busy', people: {me: 'joined', bob: 'busy'}), me).title, 'Người nhận đang bận');
    });

    test('không có lý do: suy từ trạng thái người nhận', () {
      expect(callCardOutcome(parse(call(people: {me: 'joined', bob: 'declined'})), me), CallCardOutcome.outgoingDeclined);
      expect(callCardOutcome(parse(call(people: {me: 'joined', bob: 'busy'})), me), CallCardOutcome.outgoingBusy);
      expect(callCardOutcome(parse(call(people: {me: 'joined', bob: 'missed'})), me), CallCardOutcome.outgoingNoAnswer);
    });

    test('nhóm: có chữ "nhóm" ở nhãn', () {
      final raw = call(mode: 'room', people: {me: 'left', bob: 'left', carol: 'missed'}, duration: 60);
      expect(render(raw, me).title, 'Cuộc gọi video nhóm đi');
      expect(render(call(mode: 'room', endReason: 'cancelled', people: {me: 'joined', bob: 'invited', carol: 'invited'}), me).sub,
          'Cuộc gọi video nhóm');
    });

    test('nhóm 3 người ở chế độ pair vẫn là nhóm', () {
      expect(parse(call(people: {me: 'joined', bob: 'joined', carol: 'joined'})).isGroup, isTrue);
      expect(parse(call()).isGroup, isFalse);
    });
  });

  group('thẻ cho người nhận', () {
    Map<String, dynamic> incoming({String mine = 'joined', String? endReason, int duration = 0, String media = 'video'}) =>
        call(initiator: bob, media: media, endReason: endReason, duration: duration, people: {bob: 'left', me: mine, carol: 'invited'}
          ..remove(carol));

    test('đã nhận: "Cuộc gọi video đến" + thời lượng', () {
      final r = render(incoming(mine: 'left', duration: 3723), me);
      expect(r.title, 'Cuộc gọi video đến');
      expect(r.sub, '1 giờ 2 phút 3 giây');
    });

    test('nhỡ (hết chuông hoặc người gọi huỷ): "Cuộc gọi nhỡ", màu nhấn đỏ', () {
      for (final reason in ['timeout', 'cancelled']) {
        final info = parse(incoming(mine: 'missed', endReason: reason));
        final v = buildCallCardView(info, me);
        expect(tr(v.title), 'Cuộc gọi nhỡ');
        expect(v.missed, isTrue);
        expect(v.outgoing, isFalse);
        expect(tr(v.subtitle), 'Cuộc gọi video');
      }
    });

    test('còn "invited" / "busy" khi cuộc kết thúc cũng là nhỡ', () {
      expect(callCardOutcome(parse(incoming(mine: 'invited', endReason: 'timeout')), me), CallCardOutcome.incomingMissed);
      expect(callCardOutcome(parse(incoming(mine: 'busy', endReason: 'timeout')), me), CallCardOutcome.incomingMissed);
    });

    test('tự từ chối: "Bạn đã từ chối", không đỏ', () {
      final v = buildCallCardView(parse(incoming(mine: 'declined', endReason: 'declined')), me);
      expect(tr(v.title), 'Bạn đã từ chối');
      expect(v.missed, isFalse);
    });

    test('nhóm: người khác nhận còn mình thì nhỡ', () {
      final raw = call(mode: 'room', initiator: bob, endReason: 'hangup', duration: 90, people: {bob: 'left', carol: 'left', me: 'missed'});
      expect(callCardOutcome(parse(raw), me), CallCardOutcome.incomingMissed);
      final raw2 = call(mode: 'room', initiator: bob, endReason: 'hangup', duration: 90, people: {bob: 'left', carol: 'left', me: 'left'});
      expect(render(raw2, me).title, 'Cuộc gọi video nhóm đến');
    });

    test('cùng một cuộc, hai góc nhìn khác nhau', () {
      final raw = call(initiator: bob, endReason: 'timeout', people: {bob: 'joined', me: 'missed'});
      expect(render(raw, me).title, 'Cuộc gọi nhỡ');
      expect(render(raw, bob).title, 'Không trả lời');
    });
  });

  group('dòng xem trước ở danh sách hội thoại', () {
    String preview(Map<String, dynamic> raw, String viewer) => tr(callCardPreviewText(parse(raw), viewer));

    test('nhỡ, đã nói chuyện, còn lại', () {
      expect(preview(call(initiator: bob, endReason: 'timeout', people: {bob: 'joined', me: 'missed'}), me), 'Cuộc gọi nhỡ');
      expect(preview(call(duration: 30, people: {me: 'left', bob: 'left'}), me), 'Cuộc gọi video đi');
      expect(preview(call(initiator: bob, media: 'audio', duration: 30, people: {bob: 'left', me: 'left'}), me), 'Cuộc gọi thoại đến');
      expect(preview(call(endReason: 'cancelled'), me), 'Cuộc gọi video');
      expect(preview(call(media: 'audio', endReason: 'timeout', people: {me: 'joined', bob: 'missed'}), me), 'Cuộc gọi thoại');
    });
  });

  group('bộ chuỗi dịch', () {
    test('mọi khoá call.card.* có đủ trong vi.json và en.json', () {
      final keys = vi.keys.where((k) => k.startsWith('call.card.')).toSet();
      expect(keys, isNotEmpty);
      expect(en.keys.where((k) => k.startsWith('call.card.')).toSet(), keys);
      // Mọi khoá logic có thể sinh ra đều có chữ.
      for (final media in ['audio', 'video']) {
        for (final mode in ['pair', 'room']) {
          for (final initiator in [me, bob]) {
            for (final reason in ['cancelled', 'timeout', 'declined', 'busy', 'hangup']) {
              for (final mine in ['joined', 'declined', 'missed']) {
                final info = parse(call(media: media, mode: mode, initiator: initiator, endReason: reason, people: {initiator: 'joined', initiator == me ? bob : me: mine}));
                final v = buildCallCardView(info, me);
                for (final t in [v.title, v.subtitle, callCardPreviewText(info, me)]) {
                  expect(vi.containsKey(t.key), isTrue, reason: t.key);
                  expect(en.containsKey(t.key), isTrue, reason: t.key);
                }
              }
            }
          }
        }
      }
      expect(vi['call.card.call_back'], 'GỌI LẠI');
    });
  });
}
