import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/connect/personal/data/personal_space_controller.dart';
import 'package:power_quality_analysis/features/connect/personal/presentation/friends_section.dart';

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

  testWidgets('bấm bạn đã có hội thoại → onOpenChat với đúng mã hội thoại', (tester) async {
    final server = FakeConnectServer();
    server.reply('POST /api/connect/v1/personal/session', _sessionJson());
    server.reply('GET /api/connect/v1/personal/friends', {
      'friends': [
        {'id': 'f1', 'displayName': 'Bạn Lan', 'conversationId': 'cv1'},
      ],
    });
    final c = PersonalSpaceController(dio: server.dio(_base), accountTokenProvider: () => 'cid1.account');
    addTearDown(c.dispose);

    String? opened;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: FriendsSection(controller: c, embedded: true, onOpenChat: (id) => opened = id))));
    await settle(tester);

    await tester.tap(find.byKey(const Key('friendRow_f1')));
    await settle(tester);
    expect(opened, 'cv1');
  });

  testWidgets('bạn chưa có hội thoại → gọi friends/:id/chat rồi onOpenChat', (tester) async {
    final server = FakeConnectServer();
    server.reply('POST /api/connect/v1/personal/session', _sessionJson());
    server.reply('GET /api/connect/v1/personal/friends', {
      'friends': [
        {'id': 'f2', 'displayName': 'Bạn Minh'},
      ],
    });
    server.reply('POST /api/connect/v1/personal/friends/f2/chat', {'conversationId': 'cv2'});
    final c = PersonalSpaceController(dio: server.dio(_base), accountTokenProvider: () => 'cid1.account');
    addTearDown(c.dispose);

    String? opened;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: FriendsSection(controller: c, embedded: true, onOpenChat: (id) => opened = id))));
    await settle(tester);

    await tester.tap(find.byKey(const Key('friendRow_f2')));
    await settle(tester);
    expect(opened, 'cv2');
    expect(server.requests.any((r) => r.method == 'POST' && r.path.endsWith('/friends/f2/chat')), true);
  });
}
