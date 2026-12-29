import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_http.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_w3_api.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_models.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_w3_models.dart';
import 'package:power_quality_analysis/features/connect/presentation/w3/connect_new_customer_group_screen.dart';

import 'connect_test_support.dart';

/// MaterialApp chữ to cho MỌI tuyến (màn đẩy lên).
Widget _scaledApp(double scale, Widget home) => MaterialApp(
  builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
  home: home,
);

void main() {
  connectTestSetUpAll();

  group('Nhóm mới (khách): người phụ trách, danh bạ có tìm, "Nhờ <DN> thêm người"', () {
    Map<String, dynamic> options({bool ask = true, int directory = 7}) => {
      'allowed': true, 'reason': null, 'tenantName': 'Công ty B', 'companyName': 'Cty A', 'maxMembers': 100, 'canInvite': false,
      'staff': [{'id': 's1', 'displayName': 'Chị Hoa'}],
      'colleagues': [],
      'owner': {'id': 'o1', 'displayName': 'Anh Phụ Trách', 'jobTitle': 'Trưởng phòng', 'unitName': 'Kinh doanh'},
      'directory': [
        for (var i = 0; i < directory; i++) {'id': 'd$i', 'displayName': 'Nhân viên $i', 'jobTitle': i == 0 ? 'Kế toán' : null, 'unitName': i == 0 ? 'Tài chính' : 'Kho'},
        // Trùng người đang trao đổi: không hiện hai lần.
        {'id': 's1', 'displayName': 'Chị Hoa', 'jobTitle': null, 'unitName': null},
      ],
      'canAskOwner': ask,
    };

    test('đọc phản hồi máy chủ (cả máy chủ cũ) + gộp người không trùng + chọn sẵn', () {
      final o = CustomerGroupOptions.fromJson(options());
      expect(o.owner?.displayName, 'Anh Phụ Trách');
      expect(o.canAskOwner, isTrue);
      expect(o.people.map((p) => p.id), ['s1', 'o1', 'd0', 'd1', 'd2', 'd3', 'd4', 'd5', 'd6']);
      expect(o.people[1].sub, 'Người phụ trách');
      expect(o.people[2].sub, 'Kế toán · Tài chính');
      expect(o.people[3].sub, 'Kho');
      expect(o.preselected, {'s1', 'o1'});
      final old = CustomerGroupOptions.fromJson({'allowed': true, 'staff': [{'id': 's1', 'displayName': 'A'}], 'colleagues': []});
      expect((old.owner, old.directory.length, old.canAskOwner, old.people.length), (null, 0, false, 1));
      expect(const CreateCustomerGroupBody(title: 'X', askOwner: true).toJson()['askOwner'], isTrue);
      expect(const CreateCustomerGroupBody(title: 'X').toJson().containsKey('askOwner'), isFalse);
    });

    for (final width in [320.0, 480.0]) {
      testWidgets('màn: tìm nhân viên, chọn sẵn người phụ trách, "Nhờ Công ty B thêm người" gửi askOwner (rộng $width)', (tester) async {
        await setScreen(tester, width: width, height: 900);
        final posts = <Object?>[];
        final api = ConnectCustomerW3Api(
          call: (method, path, {data, query}) async {
            if (method == 'GET' && path == 'groups/new-options') return options();
            if (method == 'POST' && path == 'groups') {
              posts.add(data);
              return {'id': 'g9', 'kind': 'group', 'title': 'Kho mới', 'people': []};
            }
            throw const ConnectApiException(status: 404);
          },
          selfId: 'cu-b1',
        );
        ConnectConversation? created;
        await tester.pumpWidget(_scaledApp(
          1.4,
          Builder(builder: (context) => Scaffold(body: TextButton(onPressed: () async => created = await showConnectNewCustomerGroup(context, api: api, meName: 'Nguyễn An'), child: const Text('open')))),
        ));
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('newGroupStaff_sub_o1')), findsOneWidget);
        expect(find.text('Người phụ trách'), findsOneWidget);
        expect(find.byKey(const Key('newGroupStaffSearch')), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.enterText(find.byKey(const Key('newGroupStaffSearch')), 'ke toan');
        await tester.pump();
        expect(find.text('Nhân viên 0'), findsOneWidget);
        expect(find.text('Nhân viên 1'), findsNothing);
        expect(find.text('Anh Phụ Trách'), findsOneWidget, reason: 'người đã chọn luôn hiện');
        await tester.tap(find.text('Nhân viên 0'));
        await tester.pump();
        await tester.enterText(find.byKey(const Key('newGroupTitle')), 'Kho mới');
        await tester.pump();
        await tester.ensureVisible(find.byKey(const Key('newGroupAskOwner')));
        await tester.pumpAndSettle();
        expect(find.text('Nhờ Công ty B thêm người'), findsOneWidget);
        await tester.tap(find.byKey(const Key('newGroupAskOwner')));
        await tester.pumpAndSettle();
        final body = posts.single as Map;
        expect(body['askOwner'], isTrue);
        expect((body['staffIds'] as List).toSet(), {'s1', 'o1', 'd0'});
        expect(created?.id, 'g9');
        expect(tester.takeException(), isNull);
      });
    }
  });
}
