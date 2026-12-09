import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/procedure/data/models/procedure_models.dart';
import 'package:power_quality_analysis/features/procedure/presentation/services/procedure_extras_api.dart';
import 'package:power_quality_analysis/features/procedure/presentation/services/procedure_workspace_api.dart';
import 'package:power_quality_analysis/features/procedure/presentation/widgets/components/procedure_option_picker.dart';
import 'package:power_quality_analysis/features/procedure/utils/procedure_settings_logic.dart';
import 'package:power_quality_analysis/features/procedure/utils/procedure_wbs_logic.dart';

class _Adapter implements HttpClientAdapter {
  final int status;
  final dynamic body;
  RequestOptions? last;
  _Adapter(this.status, this.body);

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    last = options;
    return ResponseBody.fromString(jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

ProcedureSubtaskItem _task(String id, String title, {int order = 1, double weight = 50, String status = 'open', List<ProcedureStepMaterial> materials = const []}) =>
    ProcedureSubtaskItem(id: id, title: title, order: order, weight: weight, status: status, materials: materials);

ProcedureInstance _instance(String id, {String code = 'X', String? sourceId, String startedAt = '2026-12-01T00:00:00Z', List<Map<String, dynamic>> activity = const []}) =>
    ProcedureInstance.fromJson({
      'id': id,
      'code': code,
      'title': 'T $id',
      'status': 'running',
      'createdAt': startedAt,
      'startedAt': startedAt,
      'sourceId': ?sourceId,
      'activity': activity,
    });

void main() {
  group('Trọng số WBS', () {
    test('chia đều 100, dồn phần dư vào phần tử cuối', () {
      expect(ProcedureWbsLogic.evenWeights(3), [33.33, 33.33, 33.34]);
      expect(ProcedureWbsLogic.evenWeights(4), [25, 25, 25, 25]);
      expect(ProcedureWbsLogic.evenWeights(0), isEmpty);
      expect(ProcedureWbsLogic.weightsValid(ProcedureWbsLogic.evenWeights(7)), isTrue);
    });

    test('tổng khác 100 thì không hợp lệ', () {
      expect(ProcedureWbsLogic.weightsValid([60, 39.99]), isFalse);
      expect(ProcedureWbsLogic.weightsValid([60, 40]), isTrue);
      expect(ProcedureWbsLogic.weightsValid([]), isFalse);
    });

    test('nháp ban đầu: đầu việc có sẵn, mẫu thiết bị, hoặc một dòng 100%', () {
      final existing = ProcedureWbsLogic.initialDraft(existing: [_task('a', 'Việc A', weight: 100)], template: const []);
      expect(existing.single.title, 'Việc A');

      final fromTemplate = ProcedureWbsLogic.initialDraft(existing: const [], template: [
        {'name': 'Kiểm tra'},
        {'title': 'Vệ sinh'},
        {'x': 1},
      ]);
      expect(fromTemplate.map((d) => d.title), ['Kiểm tra', 'Vệ sinh', 'Đầu việc 3']);
      expect(ProcedureWbsLogic.weightsValid(fromTemplate.map((d) => d.weight)), isTrue);

      final blank = ProcedureWbsLogic.initialDraft(existing: const [], template: const []);
      expect(blank.single.weight, 100);
    });

    test('thân lưu chỉ gồm dòng có tên và trọng số dương, vật tư chỉ mã và số lượng', () {
      final draft = [
        ProcedureSubtaskDraft(title: ' Việc 1 ', weight: 60, assigneeId: 'u1', assigneeName: 'An', materials: [
          const ProcedureStepMaterial(materialCode: 'M1', quantity: 2, materialName: 'Cáp'),
          const ProcedureStepMaterial(materialCode: '', quantity: 3),
          const ProcedureStepMaterial(materialCode: 'M2', quantity: 0),
        ]),
        ProcedureSubtaskDraft(title: 'Bỏ dở', weight: 0),
        ProcedureSubtaskDraft(title: '', weight: 40),
        ProcedureSubtaskDraft(title: 'Việc 2', weight: 40),
      ];
      final payload = ProcedureWbsLogic.payloadOf(draft);
      expect(payload.length, 2);
      expect(payload[0], {
        'title': 'Việc 1',
        'weight': 60.0,
        'assigneeId': 'u1',
        'assigneeName': 'An',
        'materials': [
          {'materialCode': 'M1', 'quantity': 2.0},
        ],
      });
      expect(payload[1].containsKey('assigneeId'), isFalse);
      expect(payload[1].containsKey('materials'), isFalse);
    });
  });

  group('Vật tư gộp của bước', () {
    const catalog = [
      ProcedureMaterialOption(code: 'A', name: 'Cáp', unit: 'm', available: 4),
      ProcedureMaterialOption(code: 'B', name: 'Vít', unit: 'cái'),
    ];

    test('cộng dồn cùng mã, bỏ đầu việc đã huỷ, tính thiếu theo tồn', () {
      final subtasks = [
        _task('1', 'V1', materials: [const ProcedureStepMaterial(materialCode: 'A', quantity: 3), const ProcedureStepMaterial(materialCode: 'B', quantity: 5)]),
        _task('2', 'V2', materials: [const ProcedureStepMaterial(materialCode: 'A', quantity: 3)]),
        _task('3', 'V3', status: 'cancelled', materials: [const ProcedureStepMaterial(materialCode: 'A', quantity: 100)]),
      ];
      final pooled = ProcedureWbsLogic.pooledDemand(subtasks, catalog);
      final a = pooled.firstWhere((l) => l.materialCode == 'A');
      expect(a.quantity, 6);
      expect(a.from, ['V1', 'V2']);
      expect(a.available, 4);
      expect(a.short, 2);
      // Kho không trả tồn: KHÔNG kết luận thiếu
      final b = pooled.firstWhere((l) => l.materialCode == 'B');
      expect(b.available, isNull);
      expect(b.short, 0);
    });

    test('phần còn lại phải đặt trừ những gì đã đặt', () {
      final pooled = ProcedureWbsLogic.pooledDemand([
        _task('1', 'V1', materials: [const ProcedureStepMaterial(materialCode: 'A', quantity: 6)]),
      ], catalog);
      final remaining = ProcedureWbsLogic.remainingDemand(pooled, [
        const ProcedureMaterialOrder(code: 'PR-1', lines: [ProcedureStepMaterial(materialCode: 'A', quantity: 4)]),
      ], catalog);
      expect(remaining.single.quantity, 2);
      final none = ProcedureWbsLogic.remainingDemand(pooled, [
        const ProcedureMaterialOrder(code: 'PR-1', lines: [ProcedureStepMaterial(materialCode: 'A', quantity: 6)]),
      ], catalog);
      expect(none, isEmpty);
    });
  });

  group('Người nhận đầu việc', () {
    test('mỗi người một dòng, cùng đơn vị với vai E lên đầu', () {
      final options = ProcedureWbsLogic.assigneeOptions(
        units: [
          {'id': 'u1', 'name': 'Phòng A'},
          {'id': 'u2', 'name': 'Phòng B'},
        ],
        members: [
          {'userId': 'b', 'displayName': 'Bình', 'unitId': 'u2', 'positionName': 'NV'},
          {'userId': 'a', 'displayName': 'An', 'unitId': 'u1', 'positionName': 'Trưởng phòng', 'isHead': true},
          {'userId': 'a', 'displayName': 'An', 'unitId': 'u2'},
          {'userId': 'c', 'displayName': 'Chi', 'unitId': 'u2'},
        ],
        eSubjectType: 'organization_unit',
        eSubjectId: 'u2',
        actorId: 'x',
      );
      expect(options.map((o) => o.userId).toList(), ['a', 'b', 'c']);
      expect(options.first.preferred, isTrue);
      expect(options.first.affiliation, contains('Phòng A · Trưởng phòng'));
      expect(options.first.affiliation, contains('Phòng B'));
    });
  });

  group('Hồ sơ liên quan', () {
    test('tách hồ sơ mẹ, nhánh rẽ (đơn vật tư nhận qua nhật ký) và nối tiếp', () {
      final parent = _instance('P', code: 'HS-P', activity: [
        {
          'id': 'a1',
          'action': 'comment',
          'actorId': 'u',
          'actorName': 'U',
          'summary': 'Mở đơn mua sắm PR-20261205-AB1',
          'createdAt': '2026-12-02T00:00:00Z',
        },
      ]);
      final order = _instance('C1', code: 'PR-20261205-AB1', sourceId: 'P');
      final next2 = _instance('C3', code: 'HS-3', sourceId: 'P', startedAt: '2026-12-04T00:00:00Z');
      final next1 = _instance('C2', code: 'HS-2', sourceId: 'P', startedAt: '2026-12-03T00:00:00Z');
      final other = _instance('Z', code: 'HS-Z');
      final groups = ProcedureWbsLogic.linkedGroups(parent, [parent, order, next2, next1, other]);
      expect(groups.parent, isNull);
      expect(groups.branches.map((i) => i.id), ['C1']);
      expect(groups.sequential.map((i) => i.id), ['C2', 'C3']);

      final fromChild = ProcedureWbsLogic.linkedGroups(order, [parent, order]);
      expect(fromChild.parent?.id, 'P');
      expect(ProcedureWbsLogic.linkedGroups(other, [parent, order, other]).isEmpty, isTrue);
    });
  });

  group('Xuất danh sách', () {
    test('bảng có dòng tiêu đề và cột như web', () {
      final table = ProcedureWbsLogic.exportTable(
        const [ProcedureExportRow(code: 'HS-1', title: 'Đề nghị', definitionName: 'Mua sắm', status: 'running', startedAt: '2026-12-05T01:00:00Z')],
        (s) => s == 'running' ? 'Đang xử lý' : s,
        (iso) => '05/12/2026',
      );
      expect(table.first, ['Mã hồ sơ', 'Tiêu đề', 'Quy trình', 'Trạng thái', 'Ngày bắt đầu']);
      expect(table[1], ['HS-1', 'Đề nghị', 'Mua sắm', 'Đang xử lý', '05/12/2026']);
    });

    test('gọi POST /instances/export với danh sách id và đọc `data`', () async {
      final adapter = _Adapter(201, {
        'data': [
          {'code': 'HS-1', 'title': 'A', 'definitionName': 'Q', 'status': 'completed', 'startedAt': '2026-12-01T00:00:00Z'},
        ],
      });
      final dio = Dio()..httpClientAdapter = adapter;
      final res = await ProcedureExtrasApi.exportInstances(dio, ['i1', 'i2']);
      expect(res.error, isNull);
      expect(res.rows.single.code, 'HS-1');
      expect(adapter.last!.path, '/api/procedure/v1/instances/export');
      expect(adapter.last!.data, {'instanceIds': ['i1', 'i2']});
    });
  });

  group('API WBS / vật tư', () {
    test('lưu phân rã gửi items + executionMode; nạp mẫu thì không gửi items', () async {
      final adapter = _Adapter(201, {'id': 'I1', 'code': 'HS', 'title': 'T', 'status': 'running', 'startedAt': '2026-12-01T00:00:00Z'});
      final dio = Dio()..httpClientAdapter = adapter;
      final saved = await ProcedureExtrasApi.setSubtasks(dio, instanceId: 'I1', items: [
        {'title': 'A', 'weight': 100.0},
      ], executionMode: 'sequential');
      expect(saved.isSuccess, isTrue);
      expect(adapter.last!.path, '/api/procedure/v1/instances/I1/subtasks');
      expect(adapter.last!.data, {
        'items': [
          {'title': 'A', 'weight': 100.0},
        ],
        'executionMode': 'sequential',
      });
      await ProcedureExtrasApi.setSubtasks(dio, instanceId: 'I1');
      expect(adapter.last!.data, <String, dynamic>{});
    });

    test('chọn thiết bị gửi assetCode', () async {
      final adapter = _Adapter(201, {'id': 'I1', 'code': 'HS', 'title': 'T', 'status': 'running', 'startedAt': '2026-12-01T00:00:00Z', 'assetCode': 'TB-1'});
      final dio = Dio()..httpClientAdapter = adapter;
      final res = await ProcedureExtrasApi.setAsset(dio, instanceId: 'I1', assetCode: 'TB-1');
      expect(res.instance!.assetCode, 'TB-1');
      expect(adapter.last!.data, {'assetCode': 'TB-1'});
    });

    test('xin vật tư gửi vật tư và quy trình đã chọn, đọc các hồ sơ vừa mở', () async {
      final adapter = _Adapter(201, {
        'opened': [
          {'kind': 'issue', 'code': 'PR-1', 'instanceId': 'x'},
          {'kind': 'purchase', 'code': 'PR-2', 'instanceId': 'y'},
        ],
        'instance': {'id': 'I1', 'code': 'HS', 'title': 'T', 'status': 'running', 'startedAt': '2026-12-01T00:00:00Z'},
      });
      final dio = Dio()..httpClientAdapter = adapter;
      final res = await ProcedureExtrasApi.requestMaterials(
        dio,
        instanceId: 'I1',
        materials: [(materialCode: 'A', quantity: 2.5)],
        issueDefinitionId: 'd1',
        purchaseDefinitionId: 'd2',
      );
      expect(res.isSuccess, isTrue);
      expect(res.openedCodes, ['PR-1', 'PR-2']);
      expect(res.instance!.id, 'I1');
      expect(adapter.last!.path, '/api/procedure/v1/instances/I1/material-requests');
      expect(adapter.last!.data, {
        'materials': [
          {'materialCode': 'A', 'quantity': 2.5},
        ],
        'issueDefinitionId': 'd1',
        'purchaseDefinitionId': 'd2',
      });
    });

    test('lỗi máy chủ trả thông điệp tiếng Việt', () async {
      final adapter = _Adapter(400, {'message': ['Tổng trọng số phải bằng 100', 'Thiếu tên']});
      final dio = Dio()..httpClientAdapter = adapter;
      final res = await ProcedureExtrasApi.setSubtasks(dio, instanceId: 'I1', items: const []);
      expect(res.isSuccess, isFalse);
      expect(res.errorMessage, 'Tổng trọng số phải bằng 100, Thiếu tên');
    });

    test('mô hình đọc thiết bị, đơn vật tư, chế độ chạy và mẫu đầu việc của vai E', () {
      final inst = ProcedureInstance.fromJson({
        'id': 'I',
        'code': 'HS',
        'title': 'T',
        'status': 'running',
        'startedAt': '2026-12-01T00:00:00Z',
        'assetCode': 'TB-9',
        'materialOrders': [
          {
            'code': 'PR-1',
            'kind': 'purchase',
            'createdAt': '2026-12-02T00:00:00Z',
            'lines': [
              {'materialCode': 'A', 'quantity': 3},
            ],
          },
        ],
        'steps': [
          {
            'id': 's1',
            'order': 1,
            'name': 'Bước 1',
            'status': 'active',
            'subtaskExecutionMode': 'sequential',
            'assignments': [
              {
                'role': 'E',
                'subjectType': 'organization_unit',
                'subjectId': 'u1',
                'eTaskConfig': {
                  'assetCode': 'TB-9',
                  'taskTemplate': [
                    {'name': 'Kiểm tra'},
                  ],
                },
              },
            ],
          },
        ],
        'subtasks': [
          {
            'id': 't1',
            'title': 'Kiểm tra',
            'weight': 100,
            'materials': [
              {'materialCode': 'A', 'quantity': 3, 'materialName': 'Cáp', 'unit': 'm'},
            ],
          },
        ],
      });
      expect(inst.assetCode, 'TB-9');
      expect(inst.materialOrders.single.kind, 'purchase');
      expect(inst.steps.single.subtaskExecutionMode, 'sequential');
      final e = inst.steps.single.assignments.single;
      expect(e.eAssetCode, 'TB-9');
      expect(e.eTaskTemplate.single['name'], 'Kiểm tra');
      expect(inst.subtasks.single.materials.single.displayName, 'Cáp');
    });
  });

  group('Chọn dự án khi tạo hồ sơ (chỉ dự án đang thực hiện)', () {
    test('chỉ giữ dự án đang thực hiện và có quyền ghi; tạm dừng / hoàn thành / huỷ / lập kế hoạch không hiện', () {
      final projects = ProcedureWorkspaceApi.relatedProjectsFromRows([
        {'id': '1', 'code': 'B', 'name': 'Tạm dừng', 'status': 'on_hold', 'myRole': 'member'},
        {'id': '2', 'code': 'A', 'name': 'Hoàn thành', 'status': 'completed', 'myRole': 'owner'},
        {'id': '3', 'code': 'C', 'name': 'Chỉ xem', 'status': 'active', 'myRole': 'viewer'},
        {'id': '4', 'code': 'D', 'name': 'Không tham gia', 'status': 'active'},
        {
          'id': '5',
          'code': 'E',
          'name': 'Theo quyền',
          'status': 'active',
          'myRole': 'viewer',
          'myPermissions': ['project.update_related', 'project.manage_members'],
        },
        {'id': '6', 'code': 'F', 'name': 'Đang chạy', 'status': 'active', 'myRole': 'owner'},
        {'id': '7', 'code': 'G', 'name': 'Đã huỷ', 'status': 'cancelled', 'myRole': 'owner'},
        {'id': '8', 'code': 'H', 'name': 'Lập kế hoạch', 'status': 'planning', 'myRole': 'owner'},
      ]);
      expect(projects.map((p) => p.id), ['5', '6']);
      final byPerm = projects.first;
      expect(byPerm.canAssignOthers, isFalse);
      expect(byPerm.canManageMembers, isTrue);
      expect(projects.last.canAssignOthers, isTrue);
      expect(projects.last.statusLabel, 'Đang thực hiện');
    });
  });

  group('Cài đặt quy trình', () {
    test('mã nhóm bỏ dấu và không trùng', () {
      expect(ProcedureSettingsLogic.toCode('Bảo trì định kỳ'), 'bao-tri-dinh-ky');
      var catalog = ProcedureGroupCatalogDraft.empty().withAdded('Mua sắm');
      catalog = catalog.withAdded('Mua  sắm!');
      expect(catalog.options.map((o) => o.code), ['mua-sam', 'mua-sam-2']);
      expect(catalog.validateNew('mua sắm'), 'Tên nhóm đã tồn tại.');
      expect(catalog.validateNew('  '), 'Nhập tên nhóm quy trình.');
      expect(catalog.validateNew('Mới'), isNull);
    });

    test('đánh lại thứ tự khi lưu, giữ cờ tự gán', () {
      final json = ProcedureGroupCatalogDraft.fromJson({
        'options': [
          {'code': 'a', 'label': 'A', 'sortOrder': 9, 'isActive': true},
          {'code': 'b', 'label': 'B', 'sortOrder': 3, 'isActive': false},
        ],
        'autoAssignEnabled': true,
      }).toJson();
      expect((json['options'] as List).map((o) => (o as Map)['sortOrder']), [1, 2]);
      expect(json['autoAssignEnabled'], true);
    });

    test('ngoại lệ duyệt: kiểm biểu mẫu, đổi chỗ, ghi đúng cấu trúc subject', () {
      final catalog = ProcedureExceptionCatalogDraft.fromJson({
        'items': [
          {
            'id': 'e1',
            'name': 'Ngoại lệ 1',
            'role': 'A',
            'subject': {'subjectType': 'position', 'subjectId': 'p1', 'subjectLabel': 'TGĐ'},
            'isActive': true,
            'sortOrder': 1,
          },
        ],
      });
      expect(catalog.validateNew(name: '', role: 'R', subjectKey: 'user:1'), 'Nhập tên ngoại lệ.');
      expect(catalog.validateNew(name: 'ngoại lệ 1', role: 'R', subjectKey: 'user:1'), 'Tên ngoại lệ đã tồn tại.');
      expect(catalog.validateNew(name: 'Mới', role: null, subjectKey: 'user:1'), 'Chọn vai của ngoại lệ.');
      expect(catalog.validateNew(name: 'Mới', role: 'R', subjectKey: null), 'Chọn chức danh hoặc người dùng.');
      expect(catalog.validateNew(name: 'Mới', role: 'R', subjectKey: 'user:1'), isNull);

      final two = catalog.withAdded(const ProcedureExceptionItem(id: 'e2', name: 'Hai', role: 'C', subjectType: 'user', subjectId: 'u9', subjectLabel: 'An'));
      final swapped = two.moved(1, -1);
      expect(swapped.items.map((e) => e.id), ['e2', 'e1']);
      expect(two.moved(0, -1).items.map((e) => e.id), ['e1', 'e2']);
      final json = swapped.toJson();
      final first = (json['items'] as List).first as Map;
      expect(first['sortOrder'], 1);
      expect(first['subject'], {'subjectType': 'user', 'subjectId': 'u9', 'subjectLabel': 'An'});
    });

    test('chủ thể: chức danh và người dùng, mỗi người một dòng', () {
      final options = ProcedureSettingsLogic.subjectOptions({
        'units': [
          {'id': 'u1', 'name': 'Phòng A'},
        ],
        'positions': [
          {'id': 'p1', 'name': 'Trưởng phòng', 'unitId': 'u1'},
        ],
        'members': [
          {'userId': 'x', 'displayName': 'An'},
          {'userId': 'x', 'displayName': 'An'},
        ],
      });
      expect(options.map((o) => o.key), ['position:p1', 'user:x']);
      expect(options.first.description, 'Chức danh · Phòng A');
    });
  });

  test('bỏ dấu tiếng Việt khi tìm trong hộp chọn', () {
    expect(foldVietnamese('Đặng Thị Hồng Ngọc'), 'dang thi hong ngoc');
    expect(foldVietnamese('Tổng Giám đốc'), 'tong giam doc');
    expect(foldVietnamese('ƯƠNG Ừ'), 'uong u');
  });
}
