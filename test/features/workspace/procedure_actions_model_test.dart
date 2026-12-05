import 'package:power_quality_analysis/features/workspace/domain/procedure_actions_model.dart';
import 'package:power_quality_analysis/features/workspace/domain/procedure_steps_model.dart';
import 'package:flutter_test/flutter_test.dart';

WorkItemProcedureSteps _steps({String status = 'running', List<String> stepStatuses = const ['active', 'pending'], int done = 0}) =>
    WorkItemProcedureSteps(
      linked: true,
      available: true,
      status: status,
      currentStepId: 's0',
      progressCompleted: done,
      progressTotal: 2,
      steps: [
        for (var i = 0; i < stepStatuses.length; i++) ProcedureStepView(id: 's$i', name: 'B$i', order: i, status: stepStatuses[i]),
      ],
    );

void main() {
  group('cổng trạng thái theo cài đặt tenant', () {
    test('mặc định cho phép mọi trạng thái', () {
      const s = ProcedureGateSettings();
      expect(startProcedureGateReason(s, 'done'), isNull);
      expect(changeProcedureGateReason(s, 'cancelled'), isNull);
    });
    test('open_only chặn việc đã đóng', () {
      final s = ProcedureGateSettings.fromJson({
        'procedureLink': {'startProcedureStatusGate': 'open_only', 'changeProcedureStatusGate': 'open_only'},
      });
      expect(startProcedureGateReason(s, 'done'), contains('đã đóng'));
      expect(startProcedureGateReason(s, 'in_progress'), isNull);
      expect(changeProcedureGateReason(s, 'cancelled'), contains('đã đóng'));
    });
    test('tổ chức tắt hẳn việc đổi', () {
      final s = ProcedureGateSettings.fromJson({'procedureLink': {'engineChangeEligibility': 'never'}});
      expect(changeProcedureGateReason(s, 'todo'), contains('Cài đặt của tổ chức'));
    });
  });

  group('procedureChangeBlockReason', () {
    test('hồ sơ còn nguyên thì cho đổi', () {
      expect(procedureChangeBlockReason(_steps()), isNull);
      expect(procedureChangeBlockReason(null), isNull);
    });
    test('hồ sơ đã kết thúc hoặc đã xử lý thì chặn', () {
      expect(procedureChangeBlockReason(_steps(status: 'completed')), contains('kết thúc'));
      expect(procedureChangeBlockReason(_steps(stepStatuses: ['completed', 'active'])), contains('đã được xử lý'));
      expect(procedureChangeBlockReason(_steps(done: 1)), contains('đã được xử lý'));
    });
  });

  test('pendingProcedureOf: chờ, bị từ chối, chưa có yêu cầu', () {
    expect(pendingProcedureOf(const ProcedureRequestState(status: 'pending', definitionId: 'd')).status, 'pending');
    final rejected = pendingProcedureOf(const ProcedureRequestState(status: 'rejected', definitionId: 'd', error: 'thiếu vai S'));
    expect(rejected.status, 'rejected');
    expect(rejected.hint, contains('thiếu vai S'));
    expect(pendingProcedureOf(null).status, 'missing');
  });

  group('quy trình khởi tạo được', () {
    final defs = <Map<String, dynamic>>[
      {
        'id': 'd1', 'code': 'QT1', 'name': 'Mua hàng', 'status': 'published',
        'steps': [
          {'assignments': [{'role': 'S', 'subjectType': 'user', 'subjectId': 'u1'}]},
        ],
      },
      {
        'id': 'd2', 'code': 'QT2', 'name': 'Chi', 'status': 'published',
        'steps': [
          {'assignments': [{'role': 'S', 'subjectType': 'position', 'subjectId': 'pos1'}]},
        ],
      },
      {'id': 'd3', 'code': 'QT3', 'name': 'Nháp', 'status': 'draft', 'steps': []},
      {
        'id': 'd4', 'code': 'QT4', 'name': 'Duyệt', 'status': 'published',
        'steps': [
          {'assignments': [{'role': 'A', 'subjectType': 'user', 'subjectId': 'u1'}]},
        ],
      },
    ];
    test('theo vai S của người dùng hoặc chức danh', () {
      final r = startableProcedures(defs, userId: 'u1', orgNodeIds: ['pos1'], canOverride: false);
      expect(r.map((e) => e.id), ['d1', 'd2']);
      expect(startableProcedures(defs, userId: 'u9', orgNodeIds: [], canOverride: false), isEmpty);
    });
    test('quản trị được ghi đè thấy mọi quy trình đã công bố', () {
      expect(startableProcedures(defs, userId: 'u9', orgNodeIds: [], canOverride: true).map((e) => e.id), ['d1', 'd2', 'd4']);
      expect(publishedProcedures(defs).length, 3);
    });
  });
}
