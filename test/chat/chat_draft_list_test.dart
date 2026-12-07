import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/features/auth/presentation/providers/auth_provider.dart';
import 'package:power_quality_analysis/features/chat/data/models/chat_models.dart';
import 'package:power_quality_analysis/features/chat/data/services/chat_draft_logic.dart';
import 'package:power_quality_analysis/features/chat/data/services/chat_draft_store.dart';
import 'package:power_quality_analysis/features/chat/presentation/providers/chat_provider.dart';
import 'package:power_quality_analysis/features/chat/presentation/widgets/components/chat_internal_view.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAuth extends AuthProvider {
  @override
  Future<void> init() async {}
  @override
  String? get userId => 'me';
  @override
  String? get tenantId => 't1';
}

class _FakeChat extends ChatProvider {
  @override
  void init() {}
  @override
  Future<void> loadPeople({bool force = false}) async {}
  @override
  Future<void> loadAliases() async {}
  @override
  Future<void> loadPresence({bool silent = false}) async {}
  @override
  Future<void> loadConversations({bool silent = false}) async {}
  @override
  List<ChatConversation> get conversations => [
    ChatConversation(id: 'g1', kind: 'group', title: 'Nhóm kỹ thuật', memberCount: 3, createdAt: ''),
  ];
}

void main() {
  testWidgets('danh sách hội thoại hiện nhãn "Chưa gửi" và nội dung nháp, mất khi xoá nháp', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.runAsync(AppI18n.instance.init);
    final store = ChatDraftStore.instance;
    store.bind(userId: 'x', tenantId: 'x');
    store.bind(userId: 'me', tenantId: 't1');

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: _FakeAuth()),
          ChangeNotifierProvider<ChatProvider>.value(value: _FakeChat()),
        ],
        child: const MaterialApp(home: Scaffold(body: ChatInternalView())),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Nhóm kỹ thuật'), findsOneWidget);
    expect(find.text('Chưa gửi'), findsNothing);

    await store.save(chatDraftScope('chat', 'g1'), 'họp lúc 9h\nnhớ mang laptop');
    await tester.pump();
    expect(find.text('Chưa gửi'), findsOneWidget);
    expect(find.text('họp lúc 9h nhớ mang laptop'), findsOneWidget);

    await store.remove(chatDraftScope('chat', 'g1'));
    await tester.pump();
    expect(find.text('Chưa gửi'), findsNothing);
    store.bind(userId: 'z', tenantId: 'z');
  });
}
