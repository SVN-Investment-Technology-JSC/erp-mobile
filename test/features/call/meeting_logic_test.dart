import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/call/domain/call_models.dart';
import 'package:power_quality_analysis/features/call/domain/meeting_logic.dart';

MeetingInfo meeting({
  String id = 'm1',
  String code = 'abc123XYZ9',
  DateTime? scheduledAt,
  DateTime? createdAt,
  DateTime? revokedAt,
  DateTime? expiresAt,
  String createdBy = 'u1',
  bool? canManage,
}) => MeetingInfo(
  id: id,
  code: code,
  title: 'Họp giao ban',
  createdBy: createdBy,
  scheduledAt: scheduledAt,
  createdAt: createdAt,
  revokedAt: revokedAt,
  expiresAt: expiresAt,
  canManage: canManage,
);

void main() {
  group('parseMeetingCode', () {
    test('link https đầy đủ', () {
      expect(parseMeetingCode('https://erp.svndts.com/meet/abc123XYZ9'), 'abc123XYZ9');
      expect(parseMeetingCode('  https://erp.svndts.com/meet/abc123XYZ9/ '), 'abc123XYZ9');
      expect(parseMeetingCode('HTTPS://ERP.SVNDTS.COM/meet/abc123XYZ9'), 'abc123XYZ9');
    });

    test('link kèm query, fragment hoặc dấu câu cuối', () {
      expect(parseMeetingCode('https://erp.svndts.com/meet/abc123XYZ9?from=zalo'), 'abc123XYZ9');
      expect(parseMeetingCode('https://erp.svndts.com/meet/abc123XYZ9#x'), 'abc123XYZ9');
      expect(parseMeetingCode('https://erp.svndts.com/meet/abc123XYZ9.'), 'abc123XYZ9');
    });

    test('dán cả đoạn chữ có link', () {
      expect(parseMeetingCode('Mời họp: https://erp.svndts.com/meet/abc123XYZ9 nhé mọi người'), 'abc123XYZ9');
    });

    test('đường dẫn, scheme riêng, thiếu https', () {
      expect(parseMeetingCode('/meet/abc123XYZ9'), 'abc123XYZ9');
      expect(parseMeetingCode('savinaerp://meet/abc123XYZ9'), 'abc123XYZ9');
      expect(parseMeetingCode('erp.svndts.com/meet/abc123XYZ9'), 'abc123XYZ9');
      expect(meetingCodeFromWebPath('/meet/abc123XYZ9?x=1'), 'abc123XYZ9');
    });

    test('gõ thẳng mã', () {
      expect(parseMeetingCode('abc123XYZ9'), 'abc123XYZ9');
      expect(parseMeetingCode(' abc-123_xyz '), 'abc-123_xyz');
    });

    test('từ chối link lạ, mã sai, đường dẫn khác', () {
      expect(parseMeetingCode(null), isNull);
      expect(parseMeetingCode(''), isNull);
      expect(parseMeetingCode('https://evil.example.com/meet/abc123XYZ9'), isNull);
      expect(parseMeetingCode('https://erp.svndts.com/modules/hrm'), isNull);
      expect(parseMeetingCode('https://erp.svndts.com/meet'), isNull);
      expect(parseMeetingCode('https://erp.svndts.com/meet/ab'), isNull);
      expect(parseMeetingCode('https://erp.svndts.com/meet/abc/def'), isNull);
      expect(parseMeetingCode('ftp://erp.svndts.com/meet/abc123XYZ9'), isNull);
      expect(parseMeetingCode('abc 123'), isNull);
      expect(parseMeetingCode('ab'), isNull);
      expect(meetingCodeFromWebPath('/chat/abc123XYZ9'), isNull);
      expect(meetingCodeFromWebPath(null), isNull);
    });
  });

  test('meetingLink dựng đúng link chia sẻ và khớp với parse', () {
    expect(meetingLink('abc123XYZ9'), 'https://erp.svndts.com/meet/abc123XYZ9');
    expect(parseMeetingCode(meetingLink('abc123XYZ9')), 'abc123XYZ9');
    expect(isValidMeetingCode('abc123XYZ9'), isTrue);
    expect(isValidMeetingCode('a b'), isFalse);
  });

  group('MeetingInfo', () {
    test('đọc JSON máy chủ, kể cả bọc trong meeting', () {
      final json = {
        'id': 'm1',
        'code': 'abc123XYZ9',
        'url': 'https://erp.svndts.com/meet/abc123XYZ9',
        'title': ' Họp tuần ',
        'createdBy': 'u1',
        'scheduledAt': '2026-12-07T02:00:00.000Z',
      };
      final a = MeetingInfo.tryParse(json)!;
      expect(a.title, 'Họp tuần');
      expect(a.scheduledAt!.toUtc(), DateTime.utc(2026, 12, 7, 2));
      expect(a.link, 'https://erp.svndts.com/meet/abc123XYZ9');
      expect(MeetingInfo.tryParse({'meeting': json})!.code, 'abc123XYZ9');
      expect(MeetingInfo.tryParse('x'), isNull);
      expect(MeetingInfo.tryParse(<String, dynamic>{}), isNull);
    });

    test('link dựng từ mã khi máy chủ không gửi url', () {
      expect(meeting().link, 'https://erp.svndts.com/meet/abc123XYZ9');
    });

    test('isMine: theo canManage, không thì theo createdBy không phân biệt hoa thường', () {
      expect(meeting(createdBy: 'U1').isMine('u1'), isTrue);
      expect(meeting(createdBy: 'u2').isMine('u1'), isFalse);
      expect(meeting(createdBy: 'u2', canManage: true).isMine('u1'), isTrue);
    });

    test('trạng thái theo giờ dự kiến, thu hồi, hết hạn', () {
      final now = DateTime(2026, 12, 7, 9);
      expect(meeting().statusAt(now), MeetingStatus.open);
      expect(meeting(scheduledAt: DateTime(2026, 12, 7, 15)).statusAt(now), MeetingStatus.upcoming);
      expect(meeting(scheduledAt: DateTime(2026, 12, 7, 9, 10)).statusAt(now), MeetingStatus.now);
      expect(meeting(scheduledAt: DateTime(2026, 12, 7, 8)).statusAt(now), MeetingStatus.now);
      expect(meeting(scheduledAt: DateTime(2026, 12, 6, 8)).statusAt(now), MeetingStatus.open);
      expect(meeting(revokedAt: DateTime(2026, 12, 7, 8)).statusAt(now), MeetingStatus.revoked);
      expect(meeting(expiresAt: DateTime(2026, 12, 7, 8)).statusAt(now), MeetingStatus.expired);
    });
  });

  test('sortMeetings: đang diễn ra, sắp tới gần nhất, rồi mới tạo gần đây; ẩn đã thu hồi', () {
    final now = DateTime(2026, 12, 7, 9);
    final items = [
      meeting(id: 'old', createdAt: DateTime(2026, 11, 1)),
      meeting(id: 'later', scheduledAt: DateTime(2026, 12, 9, 9)),
      meeting(id: 'soon', scheduledAt: DateTime(2026, 12, 7, 14)),
      meeting(id: 'now', scheduledAt: DateTime(2026, 12, 7, 9)),
      meeting(id: 'new', createdAt: DateTime(2026, 12, 6)),
      meeting(id: 'revoked', revokedAt: DateTime(2026, 12, 6)),
    ];
    expect(sortMeetings(items, now).map((m) => m.id), ['now', 'soon', 'later', 'new', 'old']);
    expect(sortMeetings(items, now, hideRevoked: false).last.id, 'revoked');
  });

  test('định dạng giờ, kiểm tra tên, câu báo lỗi, nội dung chia sẻ', () {
    expect(formatMeetingTime(DateTime(2026, 12, 7, 9, 5)), '09:05 07/12/2026');
    expect(validateMeetingTitle('  '), isNotNull);
    expect(validateMeetingTitle(null), isNotNull);
    expect(validateMeetingTitle('a' * 121), isNotNull);
    expect(validateMeetingTitle('Họp giao ban'), isNull);
    expect(meetingErrorText('not_found'), 'Cuộc họp không tồn tại hoặc bạn không có quyền.');
    expect(meetingErrorText('forbidden'), contains('mời ra'));
    expect(meetingErrorText('rate_limited'), contains('quá nhanh'));
    expect(meetingErrorText('not_supported'), contains('chưa được bật'));
    expect(meetingErrorText('too_many'), contains('tối đa'));
    expect(meetingErrorText('revoked'), contains('thu hồi'));
    expect(meetingErrorText('weird', serverMessage: 'Lỗi riêng'), 'Lỗi riêng');
    expect(meetingErrorText(null), contains('thử lại'));
    final text = meetingShareText(meeting(scheduledAt: DateTime(2026, 12, 7, 9)));
    expect(text, contains('Họp giao ban'));
    expect(text, contains('09:00 07/12/2026'));
    expect(text, endsWith('https://erp.svndts.com/meet/abc123XYZ9'));
    expect(meetingShareText(meeting()), isNot(contains('Thời gian')));
  });

  test('CallState đọc call.meeting của máy chủ, không cần conversationId', () {
    final s = CallState.tryParse({
      'callId': 'c1',
      'mode': 'room',
      'status': 'active',
      'media': 'video',
      'meeting': {'id': 'm1', 'code': 'k3m9x2tq7d4h', 'title': 'Họp tuần', 'ownerId': 'u1'},
      'participants': [
        {'userId': 'u1', 'status': 'joined'},
      ],
    })!;
    expect(s.isMeeting, isTrue);
    expect(s.meetingCode, 'k3m9x2tq7d4h');
    expect(s.meetingTitle, 'Họp tuần');
    expect(s.conversationId, isEmpty);
    expect(s.mode, 'room');
  });

  test('MeetingView của máy chủ: isOwner, lastUsedAt, expiresAt', () {
    final m = MeetingInfo.tryParse({
      'id': 'uuid',
      'code': 'k3m9x2tq7d4h',
      'url': 'https://erp.svndts.com/meet/k3m9x2tq7d4h',
      'path': '/meet/k3m9x2tq7d4h',
      'title': 'Họp giao ban',
      'description': null,
      'scheduledAt': null,
      'createdBy': 'u1',
      'createdByName': 'Nguyễn Văn A',
      'createdAt': '2026-12-06T01:00:00.000Z',
      'lastUsedAt': '2026-12-06T01:00:00.000Z',
      'expiresAt': '2027-01-05T01:00:00.000Z',
      'isOwner': true,
    })!;
    expect(m.isMine('other'), isTrue);
    expect(m.creatorName, 'Nguyễn Văn A');
    expect(m.description, isEmpty);
    expect(m.lastUsedAt, isNotNull);
    expect(m.expiresAt, isNotNull);
  });

  test('CallState cuộc gọi thường không phải họp', () {
    final s = CallState.tryParse({'callId': 'c1', 'meetingId': 'm1', 'meetingCode': 'abc123XYZ9', 'meetingTitle': 'Họp tuần', 'status': 'active'})!;
    expect(s.isMeeting, isTrue);
    expect(s.meetingCode, 'abc123XYZ9');
    expect(s.meetingTitle, 'Họp tuần');
    expect(CallState.tryParse({'callId': 'c2'})!.isMeeting, isFalse);
    expect(CallState.tryParse({'callId': 'c2', 'meetingId': ' '})!.meetingId, isNull);
  });

  group('người tham gia, giờ kết thúc, vai', () {
    test('đọc endAt, role, participants của máy chủ', () {
      final m = MeetingInfo.tryParse({
        'id': 'm1',
        'code': 'abc123XYZ9',
        'title': 'Giao ban',
        'createdBy': 'u9',
        'createdByName': 'Trần Văn Bình',
        'scheduledAt': '2030-01-02T02:00:00.000Z',
        'endAt': '2030-01-02T03:30:00.000Z',
        'isOwner': false,
        'role': 'invited',
        'participants': [
          {'userId': 'u1', 'name': 'Lê Thị A', 'positionName': 'Kế toán', 'unitName': 'Phòng Tài chính'},
          {'userId': 'u2', 'name': 'Phạm B', 'positionName': null, 'unitName': null},
          {'name': 'thiếu id'},
        ],
      })!;
      expect(m.endAt, DateTime.utc(2030, 1, 2, 3, 30).toLocal());
      expect(m.role, MeetingRole.invited);
      expect(m.isMine('u1'), isFalse);
      expect(m.roleFor('u1'), MeetingRole.invited);
      expect(m.participants.map((p) => p.userId), ['u1', 'u2']);
      expect(m.participants.first.detail, 'Kế toán · Phòng Tài chính');
      expect(m.participants.last.detail, '');
    });

    test('máy chủ cũ không có role: suy từ isOwner/canManage, thiếu cả hai thì theo người tạo', () {
      expect(MeetingInfo.tryParse({'id': 'a', 'code': 'abc123XYZ9', 'isOwner': true})!.role, MeetingRole.owner);
      expect(MeetingInfo.tryParse({'id': 'a', 'code': 'abc123XYZ9', 'canManage': false})!.role, MeetingRole.invited);
      final legacy = MeetingInfo.tryParse({'id': 'a', 'code': 'abc123XYZ9', 'createdBy': 'me'})!;
      expect(legacy.role, isNull);
      expect(legacy.endAt, isNull);
      expect(legacy.participants, isEmpty);
      expect(legacy.roleFor('me'), MeetingRole.owner);
      expect(legacy.roleFor('other'), MeetingRole.invited);
    });

    test('giờ kết thúc mặc định +60 phút, giữ giờ đã chọn; kiểm tra khoảng giờ', () {
      final start = DateTime(2030, 1, 2, 9);
      expect(meetingEndAfterStartPicked(start, null), DateTime(2030, 1, 2, 10));
      expect(meetingEndAfterStartPicked(start, DateTime(2030, 1, 2, 11)), DateTime(2030, 1, 2, 11));
      expect(validateMeetingRange(null, null), isNull);
      expect(validateMeetingRange(start, null), isNull);
      expect(validateMeetingRange(null, start), isNotNull);
      expect(validateMeetingRange(start, start), 'Giờ kết thúc phải sau giờ bắt đầu.');
      expect(validateMeetingRange(start, DateTime(2030, 1, 2, 8)), 'Giờ kết thúc phải sau giờ bắt đầu.');
      expect(validateMeetingRange(start, DateTime(2030, 1, 2, 9, 1)), isNull);
    });

    test('hiển thị khoảng giờ cùng ngày / khác ngày; trạng thái "đang diễn ra" tới giờ kết thúc', () {
      final start = DateTime(2030, 1, 2, 9);
      expect(formatMeetingRange(start, null), '09:00 02/01/2030');
      expect(formatMeetingRange(start, DateTime(2030, 1, 2, 10, 30)), '09:00 – 10:30 02/01/2030');
      expect(formatMeetingRange(start, DateTime(2030, 1, 3, 8)), '09:00 02/01/2030 – 08:00 03/01/2030');
      final long = MeetingInfo(id: 'x', code: 'abc123XYZ9', title: 't', createdBy: 'u', scheduledAt: start, endAt: DateTime(2030, 1, 2, 17));
      expect(long.statusAt(DateTime(2030, 1, 2, 16)), MeetingStatus.now);
      expect(long.statusAt(DateTime(2030, 1, 2, 17, 1)), MeetingStatus.open);
      expect(meetingShareText(long), contains('09:00 – 17:00 02/01/2030'));
    });
  });
}
