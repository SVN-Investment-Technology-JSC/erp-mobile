import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/presentation/screens/chat_thread_screen.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_http.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_w3_api.dart';
import 'package:power_quality_analysis/features/connect/data/connect_services.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_w3_models.dart';
import 'package:power_quality_analysis/features/connect/presentation/inbox/connect_staff_thread.dart';
import 'package:power_quality_analysis/features/connect/presentation/w3/connect_new_customer_group_screen.dart';

import 'connect_test_support.dart';

Widget _scaledApp(double scale, Widget home) => MaterialApp(
  builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
  home: home,
);

void main() {
  connectTestSetUpAll();

  group('"Thêm người" khi khách chưa có người phụ trách: Hộp thư chung "Nhận"', () {
    test('new-options: askVia inbox; máy chủ cũ = owner', () {
      expect(CustomerGroupOptions.fromJson({'allowed': true, 'canAskOwner': true, 'askVia': 'inbox', 'owner': null}).askVia, 'inbox');
      expect(CustomerGroupOptions.fromJson({'allowed': true}).askVia, 'owner');
    });

    for (final width in [320.0, 480.0]) {
      testWidgets('app khách: không có người phụ trách vẫn có "Thêm người", gửi askOwner (rộng $width, chữ x1.5)', (tester) async {
        await setScreen(tester, width: width, height: 900);
        final posts = <Object?>[];
        final api = ConnectCustomerW3Api(
          call: (method, path, {data, query}) async {
            if (method == 'GET' && path == 'groups/new-options') {
              return {'allowed': true, 'tenantName': 'Công ty B', 'maxMembers': 100, 'staff': [{'id': 's1', 'displayName': 'Chị Hoa'}], 'colleagues': [], 'owner': null, 'askVia': 'inbox', 'canAskOwner': false};
            }
            if (method == 'POST' && path == 'groups') {
              posts.add(data);
              return {'id': 'g2', 'kind': 'group', 'title': 'Báo giá', 'people': []};
            }
            throw const ConnectApiException(status: 404);
          },
          selfId: 'cu-1',
        );
        await tester.pumpWidget(_scaledApp(1.5, Builder(builder: (context) => Scaffold(body: TextButton(onPressed: () => showConnectNewCustomerGroup(context, api: api, meName: 'An'), child: const Text('open'))))));
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(const Key('newGroupTitle')), 'Báo giá');
        await tester.pump();
        await tester.ensureVisible(find.byKey(const Key('newGroupAskOwner')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.tap(find.byKey(const Key('newGroupAskOwner')));
        await tester.pumpAndSettle();
        expect((posts.single as Map)['askOwner'], isTrue);
      });
    }

    testWidgets('nhân viên giữ Hộp thư chung bấm thông báo: hộp "Nhận" → vào nhóm, mở khung chat; người sau nhận báo lỗi trong hộp', (tester) async {
      await setScreen(tester, width: 320, height: 760);
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final backend = await setUpConnectEnv();
      backend.addPeopleRequests.add('conv-group');
      await tester.pumpWidget(wrapApp(
        auth: TestAuth(staff: true, grants: {'connect.inbox.view', 'connect.inbox.shared'}),
        home: Builder(builder: (ctx) => Scaffold(body: TextButton(onPressed: () => openConnectStaffThreadById(ctx, 'conv-group'), child: const Text('go')))),
      ));
      await tester.tap(find.text('go'));
      await settle(tester);
      expect(find.byKey(const Key('connectAddRequestDialog')), findsOneWidget);
      expect(find.text('Khách nhờ thêm người vào nhóm này.'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const Key('connectAddRequestTake')));
      await settle(tester, frames: 10);
      expect(find.byKey(const Key('connectAddRequestDialog')), findsNothing);
      expect(find.byType(ChatThreadScreen), findsOneWidget);
      expect(backend.calls, contains('inbox.takeAddRequest'));
      // Người khác đã nhận trước: máy chủ báo, hộp giữ câu báo, không mở gì.
      final taken = showConnectAddRequestDialog(
        tester.element(find.byType(ChatThreadScreen)),
        message: 'Khách nhờ thêm người vào nhóm này.',
        take: () async => throw const ConnectApiException(status: 404, message: 'Yêu cầu đã có người nhận.'),
      );
      await settle(tester);
      await tester.tap(find.byKey(const Key('connectAddRequestTake')));
      await settle(tester);
      expect(find.text('Yêu cầu đã có người nhận.'), findsOneWidget);
      await tester.tap(find.text('Để sau'));
      await settle(tester);
      expect(await taken, isNull);
      expect(ConnectServices.instance.inbox, isNotNull);
    });
  });
}
