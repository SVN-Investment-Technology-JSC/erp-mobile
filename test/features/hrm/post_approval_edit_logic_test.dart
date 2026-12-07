import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/hrm/requests/domain/post_approval_edit_logic.dart';
import 'package:power_quality_analysis/features/hrm/requests/domain/post_approval_edit_models.dart';

Map<String, dynamic> recordJson({int editNo = 1}) => {
      'id': 'e-$editNo',
      'requestKind': 'business_trip',
      'requestId': 'r-1',
      'groupId': null,
      'batchId': 'b-1',
      'editNo': editNo,
      'employeeId': 'emp-1',
      'actorId': 'u-9',
      'actorName': 'Trần Quản Lý',
      'actorBasis': 'MANAGER_SCOPE',
      'actorBasisLabel': 'Quản lý có thẩm quyền duyệt',
      'reason': 'Khách đổi lịch',
      'changes': [
        {'field': 'destination', 'label': 'Nơi công tác', 'before': 'Hà Nội', 'after': 'Đà Nẵng'},
      ],
      'consequences': [
        {'code': 'TRIP_DAYS', 'label': 'Số ngày công tác', 'detail': '3 ngày -> 4 ngày', 'data': {'delta': 1}},
      ],
      'before': {'Nơi công tác': 'Hà Nội'},
      'after': {'Nơi công tác': 'Đà Nẵng'},
      'createdAt': '2026-12-07T03:30:00.000Z',
    };

void main() {
  group('parse hợp đồng API', () {
    test('HrmPostApprovalEditRecord đủ trường', () {
      final r = HrmPostApprovalEditRecord.fromJson(recordJson(editNo: 2));
      expect(r.id, 'e-2');
      expect(r.editNo, 2);
      expect(r.groupId, isNull);
      expect(r.actorName, 'Trần Quản Lý');
      expect(r.actorBasis, 'MANAGER_SCOPE');
      expect(r.changes.single.before, 'Hà Nội');
      expect(r.changes.single.after, 'Đà Nẵng');
      expect(r.consequences.single.code, 'TRIP_DAYS');
      expect(r.consequences.single.data['delta'], 1);
      expect(r.before['Nơi công tác'], 'Hà Nội');
      expect(r.after['Nơi công tác'], 'Đà Nẵng');
      expect(editHeadline(r), 'Lần 2 · Trần Quản Lý');
      expect(actorBasisText(r), 'Quản lý có thẩm quyền duyệt');
    });

    test('record thiếu trường không ném lỗi; nhãn căn cứ rơi về mã', () {
      final r = HrmPostApprovalEditRecord.fromJson({'id': 'x', 'actorBasis': 'APPROVER_OF_RECORD', 'editNo': '3'});
      expect(r.editNo, 3);
      expect(r.changes, isEmpty);
      expect(actorBasisText(r), 'Người đã duyệt đơn');
      expect(editHeadline(r), 'Lần 3 · Không rõ người sửa');
    });

    test('capability', () {
      final c = HrmPostApprovalCapability.fromJson({
        'requestKind': 'leave',
        'requestId': 'r-1',
        'canEdit': true,
        'reason': null,
        'reasonCode': null,
        'editableFields': ['fromAt', 'toAt', 'description'],
        'groupMemberIds': ['r-1', 'r-2'],
        'editCount': 2,
        'updatedAt': '2026-12-07T01:00:00.000Z',
      });
      expect(c.canEdit, isTrue);
      expect(c.editableFields, ['fromAt', 'toAt', 'description']);
      expect(c.groupMemberIds.length, 2);
      expect(c.editCount, 2);
      expect(c.allows('fromAt'), isTrue);
      expect(c.allows('leaveTypeId'), isFalse);
      expect(postApprovalFieldVisible('leave', 'range', c), isTrue);
      expect(postApprovalFieldVisible('leave', 'leaveType', c), isFalse);
      expect(postApprovalFieldVisible('leave', 'amount', c), isFalse);
    });

    test('preview và result', () {
      final p = HrmPostApprovalPreview.fromJson({
        'requestKind': 'leave',
        'requestId': 'r-1',
        'items': [
          {
            'requestId': 'r-1',
            'changes': [
              {'field': 'toAt', 'label': 'Đến', 'before': 'a', 'after': 'b'},
            ],
            'consequences': [
              {'code': 'LEAVE_BALANCE', 'label': 'Quỹ phép', 'detail': 'Trả lại 1 ngày'},
            ],
          },
        ],
      });
      expect(p.allChanges.single.field, 'toAt');
      expect(p.allConsequences.single.code, 'LEAVE_BALANCE');

      final res = HrmPostApprovalResult.fromJson({
        'requestKind': 'leave',
        'requestId': 'r-1',
        'edits': [recordJson()],
        'versions': {'r-1': '2026-12-07T04:00:00.000Z'},
        'replayed': true,
      });
      expect(res.edits.length, 1);
      expect(res.versions['r-1'], '2026-12-07T04:00:00.000Z');
      expect(res.replayed, isTrue);
      expect(unwrapPostApprovalData({'data': {'a': 1}}), {'a': 1});
    });
  });

  group('nút Chỉnh sửa', () {
    const can = HrmPostApprovalCapability(canEdit: true, editableFields: ['description']);
    const cannot = HrmPostApprovalCapability(canEdit: false, reasonCode: 'SELF_EDIT');

    test('chỉ hiện khi đơn đã duyệt, loại hỗ trợ và capability.canEdit', () {
      expect(showEditApprovedButton(isApproved: true, kind: 'leave', capability: can), isTrue);
      expect(showEditApprovedButton(isApproved: true, kind: 'ATTENDANCE', capability: can), isTrue);
      expect(showEditApprovedButton(isApproved: false, kind: 'leave', capability: can), isFalse);
      expect(showEditApprovedButton(isApproved: true, kind: 'leave', capability: cannot), isFalse);
      expect(showEditApprovedButton(isApproved: true, kind: 'leave', capability: null), isFalse);
      expect(showEditApprovedButton(isApproved: true, kind: 'profile_correction', capability: can), isFalse);
      expect(showEditApprovedButton(isApproved: true, kind: 'custom', capability: can), isFalse);
    });

    test('chuẩn hoá khoá loại đơn', () {
      expect(postApprovalKindOf('OT'), 'ot');
      expect(postApprovalKindOf('attendance'), 'correction');
      expect(postApprovalKindOf('overtime'), 'ot');
      expect(postApprovalKindOf('ADVANCE'), 'advance');
      expect(postApprovalKindOf('profile_correction'), isNull);
      expect(postApprovalKindOf(null), isNull);
    });

    test('lý do không sửa được', () {
      expect(postApprovalBlockedMessage(cannot), 'Bạn không thể tự chỉnh sửa đơn của chính mình.');
      expect(
        postApprovalBlockedMessage(const HrmPostApprovalCapability(canEdit: false, reason: 'Kỳ công tháng 11 đã chốt')),
        'Kỳ công tháng 11 đã chốt',
      );
      expect(postApprovalBlockedMessage(can), '');
    });
  });

  group('lý do chỉnh sửa', () {
    test('bắt buộc, tối thiểu 5 ký tự', () {
      expect(validateEditReason(''), isNotNull);
      expect(validateEditReason('   '), isNotNull);
      expect(validateEditReason('abcd'), contains('5'));
      expect(validateEditReason('  đổi   lịch  '), isNull);
      expect(validateEditReason('a' * 2001), isNotNull);
      expect(normalizeEditReason('  đổi   lịch \n họp '), 'đổi lịch họp');
    });
  });

  group('dựng body changes (chỉ trường đổi)', () {
    Map<String, dynamic> build(String kind, Map<String, dynamic> raw, PostApprovalForm Function(PostApprovalForm) edit,
        {bool Function(String)? allows, int? requested}) {
      final initial = PostApprovalForm.initial(kind, raw);
      return buildPostApprovalChanges(kind: kind, initial: initial, current: edit(initial), allows: allows, requestedAmount: requested);
    }

    final trip = {
      'fromAt': '2026-12-10T08:00',
      'toAt': '2026-12-12T17:00',
      'destination': 'Hà Nội',
      'reasonId': 'rs-1',
      'description': 'Họp khách',
    };

    test('không đổi gì thì rỗng', () {
      expect(build('business_trip', trip, (f) => f), isEmpty);
    });

    test('công tác: đổi ngày gửi cả fromAt và toAt, không gửi trường khác', () {
      final out = build('business_trip', trip, (f) => f.copyWith(toAt: '2026-12-13T17:00'));
      expect(out, {'fromAt': '2026-12-10T08:00', 'toAt': '2026-12-13T17:00'});
    });

    test('công tác: đổi nơi đến, lý do, mô tả', () {
      final out = build(
        'business_trip',
        trip,
        (f) => f.copyWith(destination: '  Đà Nẵng ', reasonId: 'rs-2', description: 'Họp khách mới'),
      );
      expect(out, {'destination': 'Đà Nẵng', 'reasonId': 'rs-2', 'description': 'Họp khách mới'});
    });

    test('đến phải sau từ; thiếu mốc báo lỗi tiếng Việt', () {
      expect(
        () => build('ot', {'fromAt': '2026-12-10T18:00', 'toAt': '2026-12-10T20:00'}, (f) => f.copyWith(toAt: '2026-12-10T17:00')),
        throwsA(isA<PostApprovalInputError>().having((e) => e.message, 'message', contains('sau'))),
      );
      expect(
        () => build('leave', {'fromAt': '2026-12-10T08:00', 'toAt': '2026-12-10T17:00'}, (f) => f.copyWith(toAt: '')),
        throwsA(isA<PostApprovalInputError>()),
      );
    });

    test('nghỉ phép: đổi loại nghỉ và giờ; OT chỉ lý do dạng reasonId', () {
      final leave = build(
        'leave',
        {'fromAt': '2026-12-10T08:00', 'toAt': '2026-12-10T17:00', 'leaveTypeId': 'lt-1'},
        (f) => f.copyWith(leaveTypeId: 'lt-2', toAt: '2026-12-11T17:00'),
      );
      expect(leave, {'fromAt': '2026-12-10T08:00', 'toAt': '2026-12-11T17:00', 'leaveTypeId': 'lt-2'});
      final ot = build('ot', {'fromAt': '2026-12-10T18:00', 'toAt': '2026-12-10T20:00', 'reasonId': 'a'}, (f) => f.copyWith(reasonId: 'b'));
      expect(ot, {'reasonId': 'b'});
    });

    test('đổi ca: khoảng ngày và ca đề xuất', () {
      final out = build(
        'shift_change',
        {'fromDate': '2026-12-10', 'toDate': '2026-12-10', 'requestedShiftId': 's-1'},
        (f) => f.copyWith(toDate: '2026-12-11', requestedShiftId: 's-2'),
      );
      expect(out, {'fromDate': '2026-12-10', 'toDate': '2026-12-11', 'requestedShiftId': 's-2'});
      expect(
        () => build('shift_change', {'fromDate': '2026-12-10', 'toDate': '2026-12-10'}, (f) => f.copyWith(toDate: '2026-12-09')),
        throwsA(isA<PostApprovalInputError>()),
      );
    });

    test('giải trình công: mốc IN/OUT thành ISO UTC của giờ địa phương', () {
      final raw = {
        'requestDate': '2026-12-08',
        'correctedPunches': [
          {'kind': 'OUT', 'at': '2026-12-08T17:00'},
        ],
      };
      final out = build('correction', raw, (f) => f.copyWith(punchKind: 'IN', punchTime: '08:15'));
      final punches = (out['punches'] as List).single as Map;
      expect(punches['kind'], 'IN');
      expect(DateTime.parse(punches['at'] as String).toLocal(), DateTime(2026, 12, 8, 8, 15));
      expect(build('correction', raw, (f) => f), isEmpty);
      expect(() => build('correction', raw, (f) => f.copyWith(punchTime: '')), throwsA(isA<PostApprovalInputError>()));
    });

    test('tạm ứng: số tiền duyệt > 0 và không vượt số đề nghị', () {
      final raw = {'requestedAmount': 5000000, 'approvedAmount': 5000000, 'description': 'Ứng lương'};
      expect(build('advance', raw, (f) => f.copyWith(approvedAmount: 3000000), requested: 5000000), {'approvedAmount': 3000000});
      expect(() => build('advance', raw, (f) => f.copyWith(approvedAmount: 0), requested: 5000000), throwsA(isA<PostApprovalInputError>()));
      expect(
        () => build('advance', raw, (f) => f.copyWith(approvedAmount: 6000000), requested: 5000000),
        throwsA(isA<PostApprovalInputError>().having((e) => e.message, 'message', contains('vượt'))),
      );
      expect(build('advance', raw, (f) => f.copyWith(description: 'Ứng tiền'), requested: 5000000), {'description': 'Ứng tiền'});
    });

    test('chỉ giữ trường máy chủ cho phép (editableFields)', () {
      const cap = HrmPostApprovalCapability(canEdit: true, editableFields: ['destination', 'description']);
      final out = build(
        'business_trip',
        trip,
        (f) => f.copyWith(toAt: '2026-12-13T17:00', destination: 'Huế', reasonId: 'rs-9', description: 'x'),
        allows: cap.allows,
      );
      expect(out, {'destination': 'Huế', 'description': 'x'});
    });

    test('đơn OT cũ không có mốc tuyệt đối: dựng từ ngày làm, qua nửa đêm sang hôm sau', () {
      final f = PostApprovalForm.initial('ot', {'workDate': '2026-12-10T00:00:00.000Z', 'startTime': '22:00:00', 'endTime': '02:00:00'});
      expect(f.fromAt, '2026-12-10T22:00');
      expect(f.toAt, '2026-12-11T02:00');
    });

    test('đơn nghỉ cũ chỉ có ngày: giờ mặc định 08:00 - 17:00', () {
      final f = PostApprovalForm.initial('leave', {'fromDate': '2026-12-10', 'toDate': '2026-12-11'});
      expect(f.fromAt, '2026-12-10T08:00');
      expect(f.toAt, '2026-12-11T17:00');
    });
  });

  group('lỗi máy chủ', () {
    test('409 HRM_STALE_VERSION: báo đã nạp lại, nhận diện là stale', () {
      final e = postApprovalErrorFrom(statusCode: 409, body: {'statusCode': 409, 'code': 'HRM_STALE_VERSION', 'message': 'x'});
      expect(e.isStale, isTrue);
      expect(e.message, kPostApprovalStaleMessage);
      expect(e.message, contains('nạp lại'));
    });

    test('409 HRM_PERIOD_LOCKED: dùng nội dung máy chủ (kỳ MM/YYYY), thiếu thì câu mặc định', () {
      final e = postApprovalErrorFrom(
        statusCode: 409,
        body: {'code': 'HRM_PERIOD_LOCKED', 'message': 'Kỳ công/lương tháng 11/2026 đã chốt, cần mở lại kỳ trước khi sửa.'},
      );
      expect(e.isPeriodLocked, isTrue);
      expect(e.message, contains('11/2026'));
      expect(postApprovalErrorFrom(statusCode: 409, body: {'code': 'HRM_PERIOD_LOCKED'}).message, kPostApprovalPeriodLockedMessage);
    });

    test('mã còn lại hiện nội dung tiếng Việt của máy chủ; thiếu thì câu theo mã', () {
      final e = postApprovalErrorFrom(statusCode: 400, body: {'code': 'HRM_COMP_OFF_ACCRUED', 'message': 'Đã cộng quỹ nghỉ bù tháng 12.'});
      expect(e.message, 'Đã cộng quỹ nghỉ bù tháng 12.');
      expect(e.kind, PostApprovalErrorKind.other);
      expect(postApprovalErrorFrom(statusCode: 400, body: {'code': 'HRM_EDIT_SELF_EDIT'}).message, contains('tự chỉnh sửa'));
      expect(postApprovalErrorFrom(statusCode: 400, body: {'code': 'HRM_POST_APPROVAL_UNSUPPORTED'}).message, contains('chưa chỉnh sửa'));
      expect(postApprovalErrorFrom(statusCode: 500, body: null).message, contains('HTTP 500'));
      expect(postApprovalErrorFrom(statusCode: 404, body: {'statusCode': 404}).message, contains('chưa hỗ trợ'));
      expect(postApprovalErrorFrom(statusCode: 400, body: {'message': ['a', 'b']}).message, 'a; b');
    });
  });

  group('hiển thị', () {
    test('diff cũ -> mới và hậu quả', () {
      const c = HrmPostApprovalChange(field: 'destination', label: 'Nơi công tác', before: 'Hà Nội', after: 'Đà Nẵng');
      expect(formatChangeDiff(c), 'Nơi công tác: Hà Nội → Đà Nẵng');
      const empty = HrmPostApprovalChange(field: 'description', label: 'Mô tả', before: '', after: 'Mới');
      expect(formatChangeDiff(empty), 'Mô tả: (trống) → Mới');
      const q = HrmPostApprovalConsequence(code: 'LEAVE_BALANCE', label: 'Quỹ phép năm', detail: 'Trừ thêm 1 ngày');
      expect(formatConsequence(q), 'Quỹ phép năm: Trừ thêm 1 ngày');
      expect(formatConsequence(const HrmPostApprovalConsequence(code: 'x', label: '', detail: 'Chỉ chi tiết')), 'Chỉ chi tiết');
    });

    test('dateTimeVn theo giờ Việt Nam (UTC+7)', () {
      expect(dateTimeVn('2026-12-07T03:30:00.000Z'), '07/12/2026 10:30');
      expect(dateTimeVn('2026-12-07T18:00:00Z'), '08/12/2026 01:00');
      expect(dateTimeVn('không phải ngày'), '');
    });

    test('idempotencyKey là UUID v4 và khác nhau mỗi lần', () {
      final a = newIdempotencyKey();
      final b = newIdempotencyKey();
      expect(a, matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')));
      expect(a, isNot(b));
    });
  });
}
