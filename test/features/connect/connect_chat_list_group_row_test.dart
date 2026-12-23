import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_parsers.dart';
import 'package:power_quality_analysis/features/connect/presentation/chat_list/connect_chat_list.dart';

import 'connect_test_support.dart';

void main() {
  connectTestSetUpAll();

  testWidgets('dòng danh sách chat của NHÓM khách có nhãn "Nhóm"', (tester) async {
    // Web trả kind:'group' trong GET chat-list; parser dựng ConnectConversation nhóm.
    final group = parseStaffConversation({'id': 'g1', 'kind': 'group', 'title': 'Nhóm dự án ABC', 'participants': []}, selfId: 'me');
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: ConnectChatListRow(item: group, selfId: 'me', onTap: () {}))));
    await tester.pump();
    expect(find.byKey(const Key('connectChatGroup_g1')), findsOneWidget);
    expect(find.text('Nhóm'), findsOneWidget);
    expect(find.text('Nhóm dự án ABC'), findsOneWidget);
  });

  testWidgets('dòng 1-1 không có nhãn "Nhóm"', (tester) async {
    final direct = parseStaffConversation({'id': 'd1', 'kind': 'direct', 'title': 'Nguyễn Văn An', 'participants': []}, selfId: 'me');
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: ConnectChatListRow(item: direct, selfId: 'me', onTap: () {}))));
    await tester.pump();
    expect(find.byKey(const Key('connectChatGroup_d1')), findsNothing);
  });
}
