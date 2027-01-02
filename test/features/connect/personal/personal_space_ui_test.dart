import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/connect/personal/data/personal_space_controller.dart';
import 'package:power_quality_analysis/features/connect/personal/presentation/personal_space.dart';

import '../connect_test_support.dart';
import '../fake_connect_server.dart';

const _base = 'https://connect.test';

Map<String, dynamic> _sessionJson() => {
      'profile': {'id': 'acc-1', 'displayName': 'Chị Lan', 'tenantCode': 'ca-nhan', 'tenantName': 'Cá nhân'},
      'accessToken': 'cx1.personal',
      'refreshToken': 'r.personal',
      'accessExpiresAt': '2099-01-01T00:00:00Z',
    };

void main() {
  connectTestSetUpAll();

  testWidgets('màn 19: không gian cá nhân hiện nhóm, tag người, sự kiện, cam kết', (tester) async {
    final server = FakeConnectServer();
    server.reply('POST /api/connect/v1/personal/session', _sessionJson());
    server.reply('GET /api/connect/v1/personal/home', {
      'items': [
        {'conversationId': 'g1', 'title': 'Lớp 12A – K2005', 'kind': 'group', 'memberCount': 32, 'upcomingEvent': 'Gặp mặt lớp 24/2', 'unreadCount': 9},
        {'conversationId': 'd1', 'title': 'Hội bóng đá thứ 7', 'kind': 'direct', 'lastText': 'Sân 5h chiều nha', 'lastSenderName': 'Tuấn'},
      ],
      'incomingRequests': [
        {'id': 'req-1', 'displayName': 'Minh'},
      ],
    });
    final c = PersonalSpaceController(dio: server.dio(_base), accountTokenProvider: () => 'cid1.account');
    addTearDown(c.dispose);

    await tester.pumpWidget(MaterialApp(home: Scaffold(body: PersonalSpace(controller: c))));
    await settle(tester);

    expect(find.text('Lớp 12A – K2005'), findsOneWidget);
    expect(find.text('32 người'), findsOneWidget);
    expect(find.text('🎉 Sự kiện: Gặp mặt lớp 24/2'), findsOneWidget);
    expect(find.text('Tuấn: Sân 5h chiều nha'), findsOneWidget);
    expect(find.text('Tạo nhóm / Mời bạn bè'), findsOneWidget);
    expect(find.byKey(const Key('personalPrivacyNote')), findsOneWidget);
    expect(find.text(kPersonalPrivacyNote), findsOneWidget);
    // Chip Bạn bè có huy hiệu số lời mời đang chờ.
    expect(find.byKey(const Key('chipFriends')), findsOneWidget);
    expect(find.byKey(const Key('chipCalendar')), findsOneWidget);
    expect(find.byKey(const Key('chipDiary')), findsNothing, reason: 'Nhật ký đã bỏ (diaryEnabled mặc định tắt)');
    expect(c.diaryEnabled, isFalse);
    expect(c.incomingCount, 1);
  });

  testWidgets('máy chủ bật lại Nhật ký (diaryEnabled): chip Nhật ký hiện', (tester) async {
    final server = FakeConnectServer();
    server.reply('POST /api/connect/v1/personal/session', {..._sessionJson(), 'settings': {'diaryEnabled': true}});
    server.reply('GET /api/connect/v1/personal/home', {'items': [], 'incomingRequests': [], 'diaryEnabled': true, 'todoOpenCount': 3, 'todoDueToday': 1});
    final c = PersonalSpaceController(dio: server.dio(_base), accountTokenProvider: () => 'cid1.account');
    addTearDown(c.dispose);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: PersonalSpace(controller: c))));
    await settle(tester);
    expect(c.diaryEnabled, isTrue);
    expect(c.home?.todoOpenCount, 3);
    expect(c.home?.todoDueToday, 1);
    expect(find.byKey(const Key('chipDiary')), findsOneWidget);
  });

  testWidgets('503 personal_not_ready → hiện "Chưa bật"', (tester) async {
    final server = FakeConnectServer();
    server.reply('POST /api/connect/v1/personal/session', {'code': 'personal_not_ready'}, status: 503);
    final c = PersonalSpaceController(dio: server.dio(_base), accountTokenProvider: () => 'cid1.account');
    addTearDown(c.dispose);

    await tester.pumpWidget(MaterialApp(home: Scaffold(body: PersonalSpace(controller: c))));
    await settle(tester);

    expect(find.text('Chưa bật'), findsOneWidget);
  });
}
