import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/call/domain/meeting_chat_share.dart';
import 'package:power_quality_analysis/features/call/domain/meeting_logic.dart';

class _Gateway implements MeetingChatGateway {
  final sent = <(String, String)>[];
  final directs = <String>[];
  bool Function(String id) fail = (_) => false;

  @override
  Future<List<MeetingChatConversation>> conversations() async => const [];

  @override
  Future<String> openDirect(String userId) async {
    directs.add(userId);
    if (userId == 'gone') throw const MeetingShareException('Người này đã nghỉ.');
    return 'd-$userId';
  }

  @override
  Future<void> send(String conversationId, String body) async {
    if (fail(conversationId)) throw const MeetingShareException('Hết quyền.');
    sent.add((conversationId, body));
  }
}

void main() {
  final meeting = MeetingInfo(
    id: 'm1',
    code: 'abc123XYZ9',
    title: 'Giao ban',
    createdBy: 'me',
    url: 'https://erp.svndts.com/meet/abc123XYZ9',
    guestUrl: 'https://erp.svndts.com/meet/abc123XYZ9?org=t1',
    allowGuests: true,
    scheduledAt: DateTime(2030, 1, 2, 9),
  );

  test('nội dung: ghi chú (gọn khoảng trắng), tên, giờ bắt đầu, link; link khách chỉ khi chủ phòng tích', () {
    final text = meetingChatShareText(meeting, note: '  Nhớ   đến sớm ', mine: true);
    expect(text, 'Nhớ đến sớm\n\nMời bạn tham gia cuộc họp "Giao ban" (09:00 02/01/2030):\nhttps://erp.svndts.com/meet/abc123XYZ9');
    expect(meetingChatShareText(meeting, includeGuest: true, mine: true), contains('?org=t1'));
    expect(meetingChatShareText(meeting, mine: true), isNot(contains('?org=')));
    // Người được mời: không bao giờ có link khách.
    expect(meetingChatShareText(meeting, includeGuest: true, mine: false), isNot(contains('?org=')));
  });

  test('gửi nhiều nơi, người chưa có hội thoại thì mở 1-1; một hội thoại chỉ nhận một tin', () async {
    final g = _Gateway();
    final r = await shareMeetingToTargets(
      const [
        MeetingShareTarget(key: 'c:g1', label: 'Nhóm 1', conversationId: 'g1'),
        MeetingShareTarget(key: 'u:em', label: 'Em', userId: 'em'),
        MeetingShareTarget(key: 'c:d-em', label: 'Em (cũ)', conversationId: 'd-em'),
      ],
      'tin',
      g,
    );
    expect(g.directs, ['em']);
    expect(g.sent.map((e) => e.$1), ['g1', 'd-em']);
    expect(r.values.every((x) => x.ok), isTrue);
    expect(meetingSharedCount(r), 2);
  });

  test('lỗi một nơi không chặn nơi khác; thử lại chỉ gửi nơi lỗi; mở 1-1 lỗi có lý do', () async {
    final g = _Gateway()..fail = (id) => id == 'g2';
    const targets = [
      MeetingShareTarget(key: 'c:g1', label: 'Nhóm 1', conversationId: 'g1'),
      MeetingShareTarget(key: 'c:g2', label: 'Nhóm 2', conversationId: 'g2'),
      MeetingShareTarget(key: 'u:gone', label: 'Đã nghỉ', userId: 'gone'),
    ];
    final first = await shareMeetingToTargets(targets, 'tin', g);
    expect(first['c:g2']!.error, 'Hết quyền.');
    expect(first['u:gone']!.error, 'Người này đã nghỉ.');
    g.fail = (_) => false;
    g.sent.clear();
    final second = await shareMeetingToTargets(targets.sublist(0, 2), 'tin', g, done: first);
    expect(g.sent.map((e) => e.$1), ['g2']);
    expect(meetingSharedCount(second), 2);
  });
}
