import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/correspondence/domain/models/correspondence_models.dart';
import 'package:power_quality_analysis/features/correspondence/utils/correspondence_config_logic.dart';
import 'package:power_quality_analysis/features/correspondence/utils/correspondence_flow_logic.dart';
import 'package:power_quality_analysis/features/correspondence/utils/correspondence_letter_logic.dart';

LetterDetail _letter({
  String stage = 'received',
  String kind = 'cv',
  String urgency = 'normal',
  String confidentiality = 'none',
  String direction = 'incoming',
  List<Map<String, dynamic>> flow = const [],
  List<Map<String, dynamic>> steps = const [],
  List<Map<String, dynamic>> assignments = const [],
  Map<String, dynamic>? directive,
}) {
  return LetterDetail.fromJson({
    'id': 'L1',
    'direction': direction,
    'displayNo': '12/CV',
    'receivedOn': '2026-12-01',
    'senderOrg': 'Sở X',
    'subject': 'Trích yếu',
    'stage': stage,
    'stageLabel': 'Tiếp nhận',
    'kind': kind,
    'urgency': urgency,
    'confidentiality': confidentiality,
    'flow': flow,
    'steps': steps,
    'assignments': assignments,
    'directive': directive,
  });
}

CorrespondenceConfig _config({String dispatchMode = 'all', List<Map<String, dynamic>>? workflows, List<Map<String, dynamic>>? catalog}) {
  return CorrespondenceConfig.fromJson({
    'settings': {'dispatchMode': dispatchMode},
    'catalog': catalog ??
        [
          {'id': 'c1', 'kind': 'letter_type', 'code': 'cv', 'name': 'Công văn', 'sortOrder': 2, 'workflowId': 'w-type', 'defaultUnitIds': ['u1', 'u2']},
          {'id': 'c2', 'kind': 'letter_type', 'code': 'qd', 'name': 'Quyết định', 'sortOrder': 1},
          {'id': 'c3', 'kind': 'letter_type', 'code': 'old', 'name': 'Cũ', 'isActive': false},
          {'id': 'c4', 'kind': 'urgency', 'code': 'normal', 'name': 'Thường'},
          {'id': 'c5', 'kind': 'urgency', 'code': 'fire', 'name': 'Hoả tốc', 'highlight': true},
        ],
    'workflows': workflows ??
        [
          {
            'id': 'w-default',
            'name': 'Mặc định',
            'direction': 'incoming',
            'isDefault': true,
            'steps': [
              {'key': 's1', 'name': 'Duyệt', 'type': 'approve'},
            ],
          },
          {
            'id': 'w-type',
            'name': 'Theo loại',
            'direction': 'incoming',
            'steps': [
              {
                'key': 'p1',
                'name': 'Phòng ban',
                'type': 'process',
                'units': [
                  {'unitId': 'u9', 'role': 'lead'},
                ],
                'lockUnits': true,
              },
            ],
          },
          {
            'id': 'w-fire',
            'name': 'Hoả tốc',
            'direction': 'incoming',
            'conditions': {
              'urgency': ['fire'],
            },
            'steps': [
              {'key': 'f1', 'name': 'Giám đốc duyệt ngay', 'type': 'approve'},
            ],
          },
          {
            'id': 'w-fire-kind',
            'name': 'Hoả tốc công văn',
            'direction': 'incoming',
            'conditions': {
              'urgency': ['fire'],
              'kinds': ['cv'],
            },
            'steps': [
              {
                'key': 'g1',
                'name': 'Bước có điều kiện',
                'type': 'approve',
                'condition': {
                  'confidentiality': ['secret'],
                  'skip': true,
                },
              },
              {'key': 'g2', 'name': 'Phòng', 'type': 'process'},
            ],
          },
          {'id': 'w-off', 'name': 'Tắt', 'direction': 'incoming', 'isActive': false, 'steps': []},
          {'id': 'w-out', 'name': 'Đi', 'direction': 'outgoing', 'isDefault': true, 'steps': []},
        ],
  });
}

void main() {
  group('Điều kiện và quy trình áp dụng', () {
    test('điều kiện trống thì khớp; bước có điều kiện chạy khi khớp hoặc bỏ qua khi khớp', () {
      const facts = LetterFacts(kind: 'cv', urgency: 'fire', confidentiality: 'secret');
      expect(CorrespondenceFlowLogic.conditionSet(null), isFalse);
      expect(CorrespondenceFlowLogic.conditionSet({'kinds': <String>[]}), isFalse);
      expect(CorrespondenceFlowLogic.matchesCondition(null, facts), isTrue);
      expect(CorrespondenceFlowLogic.stepApplies(null, facts), isTrue);
      expect(CorrespondenceFlowLogic.stepApplies({'urgency': ['fire']}, facts), isTrue);
      expect(CorrespondenceFlowLogic.stepApplies({'urgency': ['normal']}, facts), isFalse);
      expect(CorrespondenceFlowLogic.stepApplies({'confidentiality': ['secret'], 'skip': true}, facts), isFalse);
      expect(CorrespondenceFlowLogic.stepApplies({'confidentiality': ['none'], 'skip': true}, facts), isTrue);
    });

    test('quy trình chọn riêng > điều kiện nhiều nhất > theo loại văn bản > mặc định', () {
      final config = _config();
      String? pick({String kind = 'cv', String urgency = 'normal', String? id}) =>
          CorrespondenceFlowLogic.plannedWorkflow(config, 'incoming', kind, urgency: urgency, workflowId: id)?.id;
      expect(pick(id: 'w-default'), 'w-default');
      expect(pick(id: 'w-off'), 'w-type'); // quy trình đã tắt thì bỏ qua lựa chọn riêng
      expect(pick(urgency: 'fire'), 'w-fire-kind'); // hai điều kiện khớp thắng một điều kiện
      expect(pick(kind: 'qd', urgency: 'fire'), 'w-fire');
      expect(pick(), 'w-type');
      expect(pick(kind: 'qd'), 'w-default');
      expect(CorrespondenceFlowLogic.plannedWorkflow(config, 'outgoing', 'cv')?.id, 'w-out');
    });

    test('danh mục: chỉ mục đang dùng theo thứ tự, giữ mục cũ đang được dùng', () {
      final config = _config();
      final names = CorrespondenceFlowLogic.catalogOptions(config.catalog, 'letter_type').map((c) => c.code).toList();
      expect(names, ['qd', 'cv']);
      final kept = CorrespondenceFlowLogic.catalogOptions(config.catalog, 'letter_type', keep: 'old').map((c) => c.code).toList();
      expect(kept, ['old', 'qd', 'cv']);
    });
  });

  group('Bước kế tiếp của ô giao / chuyển bước', () {
    test('ở ô đầu: bước đầu của quy trình sẽ áp dụng theo phân loại đang chọn', () {
      final config = _config();
      final letter = _letter();
      final byType = CorrespondenceFlowLogic.upcomingStep(letter, config)!;
      expect(byType.type, 'process');
      expect(byType.lockUnits, isTrue);
      expect(byType.units.single.unitId, 'u9');
      final fire = CorrespondenceFlowLogic.upcomingStep(letter, config, urgency: 'fire', confidentiality: 'secret')!;
      // bước có điều kiện "bỏ qua khi bí mật" bị bỏ, bước kế là phòng ban
      expect(fire.name, 'Phòng');
      final chosen = CorrespondenceFlowLogic.upcomingStep(letter, config, workflowId: 'w-default')!;
      expect(chosen.type, 'approve');
    });

    test('đang ở một bước: ô liền sau trên thanh tiến trình, kèm phòng cố định của bước sau', () {
      final letter = _letter(
        stage: 'reviewing',
        flow: [
          {'key': 'received', 'label': 'Tiếp nhận', 'kind': 'start', 'state': 'done'},
          {'key': 'a', 'label': 'Duyệt', 'kind': 'approve', 'state': 'current'},
          {'key': 'p', 'label': 'Phòng ban', 'kind': 'process', 'state': 'todo'},
          {'key': 'closing', 'label': 'Hoàn tất', 'kind': 'end', 'state': 'todo'},
        ],
        steps: [
          {'id': 's1', 'seq': 1, 'name': 'Duyệt', 'type': 'approve', 'status': 'active', 'directs': true},
          {
            'id': 's2',
            'seq': 2,
            'name': 'Phòng ban',
            'type': 'process',
            'status': 'waiting',
            'units': [
              {'unitId': 'u1', 'role': 'lead'},
              {'unitId': 'u2', 'role': 'support'},
            ],
          },
        ],
      );
      final step = CorrespondenceFlowLogic.upcomingStep(letter, _config())!;
      expect(step.type, 'process');
      expect(step.units.map((u) => u.unitId), ['u1', 'u2']);
      expect(step.lockUnits, isFalse);

      final plan = NextStepPlan.of(letter, _config());
      expect(plan.directs, isTrue); // bước chỉ đạo (bút phê)
      expect(plan.fixed, isTrue);
      expect(plan.locked, isFalse);
      expect(plan.needsUnits, isTrue);
      expect(plan.unitsRequired, isTrue); // bút phê và còn bước phòng ban phía sau
    });

    test('kế hoạch: phòng khoá thì không phải chọn, phòng chưa cố định thì bắt buộc chọn', () {
      final config = _config();
      final locked = NextStepPlan.of(_letter(), config);
      expect(locked.locked, isTrue);
      expect(locked.needsUnits, isFalse);
      expect(locked.unitsRequired, isFalse);

      final free = NextStepPlan.of(_letter(), config, workflowId: 'w-fire-kind', urgency: 'fire', confidentiality: 'secret');
      expect(free.upcoming!.type, 'process');
      expect(free.needsUnits, isTrue);
      expect(free.unitsRequired, isTrue);
    });
  });

  group('Chặn nút khi chưa chọn đủ phòng ban', () {
    final directory = CorrespondenceDirectory.fromJson({
      'units': [
        {'id': 'u1', 'name': 'Phòng 1', 'members': []},
        {'id': 'u2', 'name': 'Phòng 2', 'members': []},
      ],
    });

    test('phòng ban gợi ý: bút phê > lượt giao trước > gợi ý của loại văn bản (phòng đầu chủ trì)', () {
      final config = _config();
      final fromType = CorrespondenceFlowLogic.suggestedUnits(config, directory, 'cv');
      expect(fromType.map((p) => '${p.unitId}:${p.role}'), ['u1:lead', 'u2:support']);
      final previous = CorrespondenceFlowLogic.suggestedUnits(config, directory, 'cv', assignments: [
        const LetterAssignment(id: 'a1', unitId: 'u2', unitName: 'Phòng 2', role: 'support'),
      ]);
      expect(previous.map((p) => p.unitId), ['u2']);
      final directed = CorrespondenceFlowLogic.suggestedUnits(
        config,
        directory,
        'cv',
        directive: const LetterDirective(byUserId: 'x', byName: 'X', createdOn: '2026-12-01', units: [LetterDirectiveUnit(unitId: 'u1', unitName: 'P1', role: 'lead')]),
      );
      expect(directed.single.unitId, 'u1');
      expect(CorrespondenceFlowLogic.suggestedUnits(config, directory, 'qd'), isEmpty);
    });

    test('cấu hình "phải chọn người xử lý" chặn khi còn phòng chưa chọn người; phải có phòng chủ trì', () {
      final config = _config(dispatchMode: 'handler');
      final letter = _letter();
      final plan = NextStepPlan.of(letter, config, workflowId: 'w-fire-kind', urgency: 'fire', confidentiality: 'secret');
      final u1 = directory.units.first;
      expect(plan.unitsBlocked(config, const []), isTrue); // chưa chọn phòng
      expect(plan.unitsBlocked(config, [UnitPick(unitId: 'u1', unit: u1, role: 'support', handlerUserId: 'h')]), isTrue); // chưa có chủ trì
      expect(plan.unitsBlocked(config, [UnitPick(unitId: 'u1', unit: u1, role: 'lead')]), isTrue); // chưa chọn người xử lý
      expect(plan.unitsBlocked(config, [UnitPick(unitId: 'u1', unit: u1, role: 'lead', handlerUserId: 'h')]), isFalse);
      final relaxed = _config();
      expect(NextStepPlan.of(letter, relaxed, workflowId: 'w-fire-kind', urgency: 'fire', confidentiality: 'secret').unitsBlocked(relaxed, [UnitPick(unitId: 'u1', unit: u1)]), isFalse);
    });
  });

  group('Cấu hình đọc / ghi giữ nguyên dữ liệu', () {
    test('settings: đọc đủ trường và ghi lại đúng thân PUT /settings (bỏ dòng ký hiệu đơn vị trống)', () {
      final config = CorrespondenceConfig.fromJson({
        'settings': {
          'incomingSuffix': 'CVĐ',
          'outgoingSuffix': 'CV',
          'archivePrefix': 'HS',
          'defaultDueDays': 5,
          'dispatchMode': 'handler',
          'clerkUserIds': ['u1'],
          'delegations': [
            {'fromUserId': 'a', 'toUserId': 'b', 'fromDate': '2026-12-01', 'toDate': '2026-12-10', 'note': 'ghi chú'},
          ],
          'orgCode': ' SVN ',
          'unitCodes': [
            {'unitId': 'u1', 'code': ' KD '},
            {'unitId': '', 'code': 'X'},
            {'unitId': 'u2', 'code': '  '},
          ],
        },
        'registers': [
          {'id': 'r1', 'direction': 'outgoing', 'name': 'Sổ đi', 'numberFormat': '{so}/{loai}', 'letterTypes': ['qd'], 'isDefault': true, 'issuedThisYear': 4},
        ],
      });
      final body = config.settings.toJson();
      expect(body['defaultDueDays'], 5);
      expect(body['dispatchMode'], 'handler');
      expect(body['orgCode'], 'SVN');
      expect(body['unitCodes'], [
        {'unitId': 'u1', 'code': 'KD'},
      ]);
      expect((body['delegations'] as List).single, {'fromUserId': 'a', 'toUserId': 'b', 'fromDate': '2026-12-01', 'toDate': '2026-12-10', 'note': 'ghi chú'});
      expect(config.books.single.numberFormat, '{so}/{loai}');
      expect(config.books.single.letterTypes, ['qd']);
      expect(config.books.single.issuedThisYear, 4);
    });

    test('quy trình: giữ nguyên các trường lạ của bước và quy trình khi lưu lại', () {
      final config = _config(workflows: [
        {
          'id': 'w1',
          'name': 'QT',
          'direction': 'incoming',
          'endActor': {'type': 'handling_unit_heads'},
          'steps': [
            {
              'key': 's1',
              'name': 'Duyệt',
              'type': 'approve',
              'approver': {'type': 'users', 'userIds': ['u1']},
              'mode': 'all',
              'rejectTo': 'clerk',
              'dueDays': 3,
              'futureField': 'giữ',
            },
          ],
        },
      ]);
      final workflow = config.workflows.single;
      expect(workflow.raw['endActor'], {'type': 'handling_unit_heads'});
      final step = workflow.steps.single.raw;
      expect(step['mode'], 'all');
      expect(step['rejectTo'], 'clerk');
      expect(step['dueDays'], 3);
      expect(step['futureField'], 'giữ');
    });

    test('thêm nhanh danh mục không trùng id', () {
      final config = _config();
      const item = CatalogItem(id: 'new', kind: 'urgency', code: 'x', name: 'X');
      final next = config.withCatalogItem(item);
      expect(next.catalog.length, config.catalog.length + 1);
      expect(next.withCatalogItem(item).catalog.length, next.catalog.length);
      expect(next.settings.dispatchMode, config.settings.dispatchMode);
    });
  });

  group('Mẫu số, ký hiệu, bước quy trình (quản trị)', () {
    test('mẫu số hợp lệ phải có {so} và chỉ dùng các phần cho phép', () {
      expect(CorrespondenceConfigLogic.numberFormatError(''), 'Nhập mẫu số.');
      expect(CorrespondenceConfigLogic.numberFormatError('abc'), 'Mẫu số phải có {so} (số thứ tự).');
      expect(CorrespondenceConfigLogic.numberFormatError('{so}/{xyz}'), 'Mẫu số có phần không hiểu: {xyz}.');
      expect(CorrespondenceConfigLogic.numberFormatError('{so}/{loai}-{coquan}'), isNull);
      expect(CorrespondenceConfigLogic.numberFormatError('{so}${'x' * 90}'), 'Mẫu số tối đa 80 ký tự.');
    });

    test('số văn bản theo mẫu, bỏ dấu nối thừa khi phần trống', () {
      expect(CorrespondenceConfigLogic.formatLetterNumber('{so}/{loai}-{coquan}', seq: 5, year: 2026, type: 'QĐ', org: 'SVN'), '05/QĐ-SVN');
      expect(CorrespondenceConfigLogic.formatLetterNumber('{so}/{loai}-{coquan}', seq: 12, year: 2026, type: 'QĐ'), '12/QĐ');
      expect(CorrespondenceConfigLogic.formatLetterNumber('{so}/{nam}', seq: 7, year: 2026), '07/2026');
    });

    test('ký hiệu viết tắt từ tên', () {
      expect(CorrespondenceConfigLogic.abbreviate('Quyết định'), 'QĐ');
      expect(CorrespondenceConfigLogic.abbreviate('Phòng Kinh doanh', stripUnitPrefix: true), 'KD');
      expect(CorrespondenceConfigLogic.abbreviate('Phòng Kinh doanh'), 'PKD');
      expect(CorrespondenceConfigLogic.abbreviate('Ban'), 'B');
    });

    test('tick "giao phòng ban xử lý" tự chèn bước phòng ban liền sau, bỏ tick thì bỏ bước đó', () {
      var steps = CorrespondenceConfigLogic.starterSteps('outgoing');
      expect(steps.map((s) => s['type']), ['check', 'approve', 'approve']);
      expect(CorrespondenceConfigLogic.assignsNext(steps, 0), isFalse);
      steps = CorrespondenceConfigLogic.setAssignsNext(steps, 0, true);
      expect(steps.map((s) => s['type']), ['check', 'process', 'approve', 'approve']);
      expect(CorrespondenceConfigLogic.assignsNext(steps, 0), isTrue);
      steps = CorrespondenceConfigLogic.setAssignsNext(steps, 0, false);
      expect(steps.map((s) => s['type']), ['check', 'approve', 'approve']);
      // ô đầu (-1): chèn ngay đầu danh sách
      final fromStart = CorrespondenceConfigLogic.setAssignsNext(steps, -1, true);
      expect(fromStart.first['type'], 'process');
    });

    test('đổi loại bước giữ tên tự đặt, đổi tên mặc định theo loại mới', () {
      final approve = {'key': 'k1', 'name': 'Lãnh đạo duyệt / chỉ đạo', 'type': 'approve', 'approver': {'type': 'choose', 'pool': 'leaders'}, 'dueDays': 2};
      final toCheck = CorrespondenceConfigLogic.changeStepType(approve, 'check', 0);
      expect(toCheck['type'], 'check');
      expect(toCheck['key'], 'k1');
      expect(toCheck['dueDays'], 2);
      expect(toCheck.containsKey('approver'), isFalse);
      expect(toCheck['name'], 'Văn thư kiểm tra');
      final custom = {...approve, 'name': 'Giám đốc ký'};
      expect(CorrespondenceConfigLogic.changeStepType(custom, 'process', 1)['name'], 'Giám đốc ký');
    });

    test('luật người duyệt đổi kiểu thì có giá trị khởi đầu đúng', () {
      expect(CorrespondenceConfigLogic.ruleFor('users', {'type': 'choose', 'pool': 'leaders'}), {'type': 'users', 'userIds': <String>[]});
      expect(CorrespondenceConfigLogic.ruleFor('choose', {'type': 'users', 'userIds': ['a']}), {'type': 'choose', 'pool': 'leaders'});
      final same = {'type': 'positions', 'positionIds': ['p']};
      expect(identical(CorrespondenceConfigLogic.ruleFor('positions', same), same), isTrue);
    });

    test('thân lưu quy trình: bỏ điều kiện trống, tự hoàn tất thì không gửi người làm ô cuối', () {
      final body = CorrespondenceConfigLogic.workflowBody({
        'name': ' QT ',
        'description': '',
        'isActive': true,
        'isDefault': false,
        'startName': ' ',
        'endName': 'Xong',
        'autoStart': false,
        'endActor': {'type': 'handling_unit_heads'},
        'autoEnd': true,
        'archive': true,
        'conditions': {'urgency': <String>[]},
        'steps': <Map<String, dynamic>>[],
      }, 'incoming');
      expect(body['name'], 'QT');
      expect(body.containsKey('description'), isFalse);
      expect(body.containsKey('startName'), isFalse);
      expect(body['endName'], 'Xong');
      expect(body['endActor'], isNull);
      expect(body['conditions'], isNull);
      expect(body['direction'], 'incoming');
    });

    test('nhãn luồng và cảnh báo bút phê không có bước phòng ban phía sau', () {
      final steps = <Map<String, dynamic>>[
        {'type': 'approve', 'name': 'A', 'directs': true},
        {'type': 'approve', 'name': ''},
      ];
      expect(CorrespondenceConfigLogic.flowLabels(direction: 'incoming', steps: steps), ['Văn thư tiếp nhận', 'A', 'Lãnh đạo duyệt / chỉ đạo', 'Văn thư hoàn tất, lưu trữ']);
      expect(CorrespondenceConfigLogic.directsWithoutProcess(steps, 0), isTrue);
      steps.add({'type': 'process', 'name': 'P'});
      expect(CorrespondenceConfigLogic.directsWithoutProcess(steps, 0), isFalse);
    });

    test('điều kiện hiển thị dạng chữ theo tên danh mục', () {
      final catalog = _config().catalog;
      expect(
        CorrespondenceConfigLogic.conditionText({'urgency': ['fire'], 'kinds': ['qd', 'zzz']}, catalog),
        'Loại văn bản: Quyết định, zzz; Độ khẩn: Hoả tốc',
      );
      expect(CorrespondenceConfigLogic.conditionText(null, catalog), '');
    });
  });

  group('Sửa thông tin công văn đến kèm phân loại sơ bộ', () {
    test('ô trống là xoá giá trị, dấu niêm phong chỉ có nghĩa với văn bản mật', () {
      final intake = CorrespondenceLetterLogic.intakeCheckPayload(
        envelopeStatus: 'damaged',
        sealed: true,
        restricted: false,
        pageCount: '',
        copyCount: ' 3 ',
        addressedTo: '  ',
        addressedUserId: '',
      );
      expect(intake, {'envelopeStatus': 'damaged', 'sealed': false, 'pageCount': null, 'copyCount': 3, 'addressedTo': null, 'addressedUserId': null});
      final restricted = CorrespondenceLetterLogic.intakeCheckPayload(
        envelopeStatus: 'intact',
        sealed: true,
        restricted: true,
        pageCount: '12',
        copyCount: '',
        addressedTo: ' Ông A ',
        addressedUserId: 'u1',
      );
      expect(restricted['sealed'], isTrue);
      expect(restricted['pageCount'], 12);
      expect(restricted['addressedTo'], 'Ông A');
      expect(restricted['addressedUserId'], 'u1');
    });

    test('thân PATCH công văn đến gộp phân loại sơ bộ; công văn đi không có', () {
      final incoming = CorrespondenceLetterLogic.editPayload(
        incoming: true,
        subject: ' TY ',
        dueOn: '2026-12-20',
        senderOrg: 'Sở',
        receivedOn: '2026-12-01',
        intake: CorrespondenceLetterLogic.intakeCheckPayload(
          envelopeStatus: 'electronic',
          sealed: false,
          restricted: false,
          pageCount: '1',
          copyCount: '',
          addressedTo: '',
          addressedUserId: '',
        ),
      );
      expect(incoming['subject'], 'TY');
      expect(incoming['envelopeStatus'], 'electronic');
      expect(incoming['pageCount'], 1);
      expect(incoming.containsKey('addressedUserId'), isTrue);
      final outgoing = CorrespondenceLetterLogic.editPayload(incoming: false, subject: 'x', dueOn: '', recipient: 'Nơi', intake: {'envelopeStatus': 'x'});
      expect(outgoing.containsKey('envelopeStatus'), isFalse);
    });

    test('chi tiết công văn đọc người nhận đích danh và phòng cố định của bước', () {
      final letter = LetterDetail.fromJson({
        'id': 'L',
        'direction': 'incoming',
        'displayNo': '1',
        'receivedOn': '2026-12-01',
        'senderOrg': 'S',
        'subject': 'T',
        'stage': 'received',
        'stageLabel': 'x',
        'addressedTo': 'Ông B',
        'addressedUserId': 'u7',
        'steps': [
          {
            'id': 's',
            'seq': 1,
            'name': 'P',
            'type': 'process',
            'units': [
              {'unitId': 'u1', 'role': 'support'},
            ],
            'lockUnits': true,
          },
        ],
      });
      expect(letter.addressedTo, 'Ông B');
      expect(letter.addressedUserId, 'u7');
      expect(letter.steps.single.lockUnits, isTrue);
      expect(letter.steps.single.units.single, (unitId: 'u1', role: 'support'));
    });
  });

  test('trạng thái đọc quyền quản lý ủy quyền', () {
    final status = CorrespondenceStatus.fromJson({
      'capabilities': {'canManageDelegations': true},
    });
    expect(status.canManageDelegations, isTrue);
    expect(CorrespondenceStatus.fromJson({}).canManageDelegations, isFalse);
    // sanity: JSON encode không lỗi với cấu hình
    expect(() => jsonEncode(_config().settings.toJson()), returnsNormally);
  });
}
