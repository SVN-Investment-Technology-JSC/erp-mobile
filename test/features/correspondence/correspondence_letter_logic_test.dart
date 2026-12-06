import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/correspondence/domain/models/correspondence_models.dart';
import 'package:power_quality_analysis/features/correspondence/utils/correspondence_letter_logic.dart';

LetterDetail _letter({
  String stage = 'received',
  List<Map<String, dynamic>> flow = const [],
  List<Map<String, dynamic>> assignments = const [],
}) {
  return LetterDetail.fromJson({
    'id': 'L1',
    'direction': 'incoming',
    'displayNo': '12/CV',
    'receivedOn': '2026-12-01',
    'senderOrg': 'Sở X',
    'subject': 'Trích yếu',
    'stage': stage,
    'stageLabel': 'Tiếp nhận',
    'flow': flow,
    'assignments': assignments,
  });
}

void main() {
  group('contentTypeOf (như web contentTypeOf)', () {
    test('nhận đuôi Office, PDF, ảnh, không phân biệt hoa thường', () {
      expect(CorrespondenceLetterLogic.contentTypeOf('a.PDF'), 'application/pdf');
      expect(CorrespondenceLetterLogic.contentTypeOf('b.doc'), 'application/msword');
      expect(CorrespondenceLetterLogic.contentTypeOf('c.xlsx'), 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');
      expect(CorrespondenceLetterLogic.contentTypeOf('d.pptx'), 'application/vnd.openxmlformats-officedocument.presentationml.presentation');
      expect(CorrespondenceLetterLogic.contentTypeOf('e.jpeg'), 'image/jpeg');
    });
    test('không có đuôi hoặc đuôi lạ là tệp nhị phân', () {
      expect(CorrespondenceLetterLogic.contentTypeOf('README'), 'application/octet-stream');
      expect(CorrespondenceLetterLogic.contentTypeOf('a.'), 'application/octet-stream');
      expect(CorrespondenceLetterLogic.contentTypeOf('x.abc'), 'application/octet-stream');
    });
  });

  group('upcomingNode / dispatchNeedsUnits', () {
    final processFlow = [
      {'key': 'received', 'label': 'Văn thư tiếp nhận', 'kind': 'start', 'state': 'current'},
      {'key': 'step-1', 'label': 'Phòng ban xử lý', 'kind': 'process', 'state': 'todo'},
      {'key': 'closing', 'label': 'Hoàn tất', 'kind': 'end', 'state': 'todo'},
    ];
    final approveFlow = [
      {'key': 'received', 'label': 'Văn thư tiếp nhận', 'kind': 'start', 'state': 'current'},
      {'key': 'step-1', 'label': 'Lãnh đạo xem xét', 'kind': 'approve', 'state': 'todo'},
      {'key': 'closing', 'label': 'Hoàn tất', 'kind': 'end', 'state': 'todo'},
    ];
    final directEnd = [
      {'key': 'received', 'label': 'Văn thư tiếp nhận', 'kind': 'start', 'state': 'current'},
      {'key': 'closing', 'label': 'Hoàn tất', 'kind': 'end', 'state': 'todo'},
    ];

    test('bước kế tiếp là phòng ban thì phải chọn phòng ban', () {
      final letter = _letter(flow: processFlow);
      expect(CorrespondenceLetterLogic.upcomingNode(letter.flow)?.label, 'Phòng ban xử lý');
      expect(CorrespondenceLetterLogic.dispatchNeedsUnits(letter), isTrue);
    });
    test('bước kế tiếp là bước duyệt thì không chọn phòng ban', () {
      final letter = _letter(flow: approveFlow);
      expect(CorrespondenceLetterLogic.upcomingNode(letter.flow)?.kind, 'approve');
      expect(CorrespondenceLetterLogic.dispatchNeedsUnits(letter), isFalse);
    });
    test('không còn bước giữa (ô cuối) thì không có bước kế tiếp', () {
      final letter = _letter(flow: directEnd);
      expect(CorrespondenceLetterLogic.upcomingNode(letter.flow), isNull);
      expect(CorrespondenceLetterLogic.dispatchNeedsUnits(letter), isFalse);
    });
    test('không đọc được thanh tiến trình thì giữ cách cũ (chọn phòng ban)', () {
      expect(CorrespondenceLetterLogic.dispatchNeedsUnits(_letter()), isTrue);
    });
  });

  group('đôn đốc', () {
    test('chỉ phòng chưa gửi, không phải phòng để biết, không chờ phối hợp, ở bước phòng ban', () {
      final assignments = [
        {'id': 'a1', 'unitId': 'u1', 'unitName': 'P1', 'role': 'lead', 'status': 'pending', 'waitingFor': []},
        {'id': 'a2', 'unitId': 'u2', 'unitName': 'P2', 'role': 'support', 'status': 'submitted'},
        {'id': 'a3', 'unitId': 'u3', 'unitName': 'P3', 'role': 'info', 'status': 'pending'},
        {'id': 'a4', 'unitId': 'u4', 'unitName': 'P4', 'role': 'lead', 'status': 'pending', 'waitingFor': ['P5']},
        {'id': 'a5', 'unitId': 'u5', 'unitName': 'P5', 'role': 'support', 'status': 'pending'},
      ];
      final processing = _letter(stage: 'processing', assignments: assignments);
      expect(CorrespondenceLetterLogic.remindableAssignments(processing).map((a) => a.id), ['a1', 'a5']);
      expect(CorrespondenceLetterLogic.remindableAssignments(_letter(stage: 'reviewing', assignments: assignments)), isEmpty);
    });
    test('thân yêu cầu bỏ assignmentIds khi trống và cắt khoảng trắng lời nhắn', () {
      expect(CorrespondenceLetterLogic.remindPayload(reason: 'late', note: '  gấp  '), {'reason': 'late', 'note': 'gấp'});
      expect(
        CorrespondenceLetterLogic.remindPayload(reason: 'other', note: 'x', assignmentIds: ['a1']),
        {'reason': 'other', 'note': 'x', 'assignmentIds': ['a1']},
      );
    });
  });

  group('sửa công văn', () {
    test('công văn đến gửi thông tin vào sổ', () {
      final body = CorrespondenceLetterLogic.editPayload(
        incoming: true,
        subject: ' Trích yếu ',
        dueOn: '2026-12-10',
        senderOrg: 'Sở X',
        senderRef: '01/SX',
        senderDate: '2026-11-30',
        receivedOn: '2026-12-01',
        recipient: 'bỏ qua',
      );
      expect(body, {
        'senderOrg': 'Sở X',
        'senderRef': '01/SX',
        'senderDate': '2026-11-30',
        'subject': 'Trích yếu',
        'receivedOn': '2026-12-01',
        'dueOn': '2026-12-10',
      });
    });
    test('công văn đi gửi trích yếu, nơi nhận, hạn, danh nghĩa', () {
      final body = CorrespondenceLetterLogic.editPayload(
        incoming: false,
        subject: 'S',
        dueOn: '',
        recipient: ' UBND ',
        sentAs: 'person',
        senderOrg: 'bỏ qua',
      );
      expect(body, {'subject': 'S', 'recipient': 'UBND', 'dueOn': '', 'sentAs': 'person'});
    });
  });

  group('chọn người duyệt bước sắp tới', () {
    test('đọc phản hồi step-choice', () {
      expect(StepChoice.fromResponse({'choice': null}), isNull);
      expect(StepChoice.fromResponse('x'), isNull);
      final choice = StepChoice.fromResponse({
        'choice': {
          'stepName': 'Lãnh đạo duyệt',
          'candidates': [
            {'userId': 'u1', 'name': 'An', 'detail': 'Giám đốc'},
            {'userId': '', 'name': 'Rỗng'},
            {'userId': 'u2', 'name': 'Bình'},
          ],
        },
      })!;
      expect(choice.stepName, 'Lãnh đạo duyệt');
      expect(choice.candidates.map((c) => c.userId), ['u1', 'u2']);
      expect(choice.candidates.first.detail, 'Giám đốc');
      expect(choice.candidates.last.detail, isNull);
    });
    test('gắn người duyệt đúng tên trường theo thao tác', () {
      expect(CorrespondenceLetterLogic.withAssignee({'note': 'a'}, null), {'note': 'a'});
      expect(CorrespondenceLetterLogic.withAssignee({'note': 'a'}, ''), {'note': 'a'});
      expect(CorrespondenceLetterLogic.withAssignee({'note': 'a'}, 'u1'), {'note': 'a', 'assigneeUserId': 'u1'});
      expect(CorrespondenceLetterLogic.withAssignee({}, 'u1', approve: true), {'nextAssigneeUserId': 'u1'});
    });
    test('chặn nút khi đang tải hoặc cần chọn mà chưa chọn', () {
      const choice = StepChoice(stepName: 'B', candidates: [StepChoiceCandidate(userId: 'u1', name: 'A')]);
      expect(CorrespondenceLetterLogic.choiceBlocks(loading: true), isTrue);
      expect(CorrespondenceLetterLogic.choiceBlocks(loading: false), isFalse);
      expect(CorrespondenceLetterLogic.choiceBlocks(loading: false, choice: choice), isTrue);
      expect(CorrespondenceLetterLogic.choiceBlocks(loading: false, choice: choice, assigneeUserId: 'u1'), isFalse);
    });
  });

  test('vé tải ưu tiên kiểu nội dung của máy chủ', () {
    final withType = AttachmentTicket.fromJson({'downloadUrl': 'u', 'fileName': 'a.doc', 'contentType': 'application/msword'});
    final without = AttachmentTicket.fromJson({'downloadUrl': 'u', 'fileName': 'a.doc'});
    expect(withType.contentTypeOr('application/octet-stream'), 'application/msword');
    expect(without.contentTypeOr('application/pdf'), 'application/pdf');
  });
}
