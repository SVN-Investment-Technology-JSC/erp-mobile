import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/hrm/data/models/hrm_models.dart';
import 'package:power_quality_analysis/features/hrm/requests/data/approval_hidden_store.dart';
import 'package:power_quality_analysis/features/hrm/requests/domain/approval_need_action.dart';
import 'package:power_quality_analysis/features/hrm/requests/domain/approval_progress_logic.dart';

HrmRequestItem _req(String id, {HrmRequestStatus status = HrmRequestStatus.pending, HrmRequestType type = HrmRequestType.leave}) =>
    HrmRequestItem(
      id: id,
      type: type,
      title: 'Don $id',
      employeeId: 'e1',
      employeeName: 'Nguyen A',
      employeeCode: 'NV1',
      department: 'KT',
      requestDate: DateTime(2026, 12, 3),
      reason: 'x',
      status: status,
    );

const ApprovalCaps _caps = (userId: 'u1', approveAll: false, approve: true, loaded: true);

DirectApprovalSummary _summary(String kind, String id, {required bool myPartDone}) => DirectApprovalSummary(
      requestKind: kind,
      requestId: id,
      approvedCount: myPartDone ? 1 : 0,
      requiredCount: 2,
      approvers: const [],
      myPartDone: myPartDone,
      waitingFor: const [],
    );

void main() {
  group('needsMyAction / requestsNeedingMyAction', () {
    test('don myPartDone khong tinh vao can toi xu ly', () {
      final all = [_req('a'), _req('b'), _req('c')];
      final direct = {
        directApprovalKey('leave', 'b'): _summary('leave', 'b', myPartDone: true),
        directApprovalKey('leave', 'c'): _summary('leave', 'c', myPartDone: false),
      };
      final out = requestsNeedingMyAction(all, direct: direct, hiddenKeys: const {}, caps: _caps);
      expect(out.map((e) => e.id), ['a', 'c']);
    });

    test('don da xong, khong du quyen, da an cuc bo deu bi loai', () {
      final all = [
        _req('a'),
        _req('done', status: HrmRequestStatus.approved),
        _req('hidden'),
      ];
      var out = requestsNeedingMyAction(all, direct: const {}, hiddenKeys: {directApprovalKey('leave', 'hidden')}, caps: _caps);
      expect(out.map((e) => e.id), ['a']);
      out = requestsNeedingMyAction(all, direct: const {}, hiddenKeys: const {}, caps: (userId: 'u1', approveAll: false, approve: false, loaded: true));
      expect(out, isEmpty);
    });

    test('chua nap duoc quyen thi chi xet trang thai cho', () {
      final out = requestsNeedingMyAction(
        [_req('a'), _req('d', status: HrmRequestStatus.rejected)],
        direct: const {},
        hiddenKeys: const {},
        caps: (userId: null, approveAll: false, approve: false, loaded: false),
      );
      expect(out.map((e) => e.id), ['a']);
    });

    test('may chu cu khong co co myPartDone: giu hanh vi cu cho toi khi duyet', () {
      final all = [_req('a'), _req('b')];
      expect(requestsNeedingMyAction(all, direct: const {}, hiddenKeys: const {}, caps: _caps).length, 2);
      expect(requestsNeedingMyAction(all, direct: const {}, hiddenKeys: {directApprovalKey('leave', 'a')}, caps: _caps).length, 1);
    });

    test('so tab: lay so nho hon giua may chu va cuc bo', () {
      expect(resolveMineCount(local: 2, server: 3), 2);
      expect(resolveMineCount(local: 4, server: 3), 3);
      expect(resolveMineCount(local: 2), 2);
    });
  });

  group('ApprovalHiddenStore', () {
    test('hide / unhide va thong bao', () {
      final store = ApprovalHiddenStore();
      var n = 0;
      store.addListener(() => n++);
      store.hide('LEAVE', '1');
      store.hide('leave', '1');
      expect(store.isHidden('leave', '1'), isTrue);
      expect(n, 1);
      store.unhide('leave', '1');
      expect(store.isHidden('leave', '1'), isFalse);
      expect(n, 2);
    });
  });

  testWidgets('the Don tu: don myPartDone khong hien, duyet xong bien mat ngay, so dem khop', (tester) async {
    final store = ApprovalHiddenStore();
    final all = [_req('a'), _req('b'), _req('c', type: HrmRequestType.overtime)];
    final direct = {directApprovalKey('leave', 'b'): _summary('leave', 'b', myPartDone: true)};

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ListenableBuilder(
          listenable: store,
          builder: (context, _) {
            final list = requestsNeedingMyAction(all, direct: direct, hiddenKeys: store.keys, caps: _caps);
            return Column(children: [
              Text('count:${list.length}'),
              for (final r in list) Text('item:${r.id}'),
            ]);
          },
        ),
      ),
    ));

    expect(find.text('count:2'), findsOneWidget);
    expect(find.text('item:a'), findsOneWidget);
    expect(find.text('item:b'), findsNothing);
    expect(find.text('item:c'), findsOneWidget);

    store.hide('leave', 'a');
    await tester.pump();
    expect(find.text('count:1'), findsOneWidget);
    expect(find.text('item:a'), findsNothing);

    store.unhide('leave', 'a');
    await tester.pump();
    expect(find.text('count:2'), findsOneWidget);
  });
}
