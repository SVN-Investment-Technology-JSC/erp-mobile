import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/features/chat/data/models/chat_models.dart';
import 'package:power_quality_analysis/features/chat/data/services/chat_draft_store.dart';
import 'package:power_quality_analysis/features/chat/domain/chat_emoji_logic.dart';
import 'package:power_quality_analysis/features/chat/domain/chat_sticker_logic.dart';
import 'package:power_quality_analysis/features/chat/presentation/screens/chat_thread_screen.dart';
import 'package:power_quality_analysis/features/connect/data/connect_chat_mapper.dart';
import 'package:power_quality_analysis/features/connect/data/connect_services.dart';
import 'package:power_quality_analysis/features/connect/data/mock/mock_connect_backend.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_models.dart';
import 'package:power_quality_analysis/features/connect/presentation/chat/connect_chat_thread_backend.dart';
import 'package:power_quality_analysis/features/connect/presentation/inbox/connect_staff_thread.dart';

import 'connect_test_support.dart';

/// Chat khách phía nhân viên ngang bằng chat nội bộ (29/12): nhắn riêng từ nhóm, ảnh nhóm ở đầu khung, dòng phụ như web...
void main() {
  connectTestSetUpAll();
  setUpAll(() async {
    await ChatStickerCatalog.load();
    await ChatEmojiCatalog.load();
  });

  late MockConnectBackend backend;
  HttpOverrides? previous;

  setUp(() async {
    backend = await setUpConnectEnv();
    previous = HttpOverrides.current;
    HttpOverrides.global = RecordingHttpOverrides();
    ChatDraftStore.instance.bind(userId: 'reset', tenantId: 'reset');
  });
  tearDown(() => HttpOverrides.global = previous);

  /// Mở khung chat khách phía nhân viên đúng như app (qua `openConnectStaffThread`).
  Future<void> openStaff(WidgetTester tester, String conversationId, {ConnectStaffDirectOpener? openStaffDirect, double width = 400}) async {
    await setScreen(tester, width: width, height: 900);
    final auth = TestAuth(staff: true, grants: {'connect.inbox.view', 'connect.inbox.manage'});
    final item = await ConnectServices.instance.inbox.conversation(conversationId);
    await tester.pumpWidget(wrapApp(
      auth: auth,
      home: Builder(
        builder: (ctx) => Scaffold(
          body: TextButton(key: const Key('go'), onPressed: () => openConnectStaffThread(ctx, item, openStaffDirect: openStaffDirect), child: const Text('go')),
        ),
      ),
    ));
    await tester.tap(find.byKey(const Key('go')));
    await settle(tester, frames: 12);
  }

  group('#27 bấm người gửi trong nhóm khách', () {
    testWidgets('khách → mở hội thoại 1-1 với khách đó (như "Nhắn riêng"); không còn báo lỗi', (tester) async {
      backend.append('demo', 'conv-group', 'cust-1', 'Em cũng cần hỏi giá');
      await openStaff(tester, 'conv-group');
      expect(find.byType(ChatThreadScreen), findsOneWidget);
      final msg = backend.tenant('demo').messages['conv-group']!.last;
      await tester.tap(find.byKey(Key('senderName-${msg.id}')));
      await settle(tester, frames: 14);
      expect(find.text('Không mở được cuộc trò chuyện.'), findsNothing);
      expect(find.byType(ChatThreadScreen, skipOffstage: false), findsNWidgets(2), reason: 'mở thêm khung chat 1-1 với khách');
      expect(find.text('Chào anh, em cần báo giá lô hàng mới.'), findsOneWidget, reason: 'đúng hội thoại 1-1 của khách');
    });

    testWidgets('đồng nghiệp → mở chat nội bộ 1-1 (không được thì báo ngắn)', (tester) async {
      final asked = <String>[];
      backend.append('demo', 'conv-group', 'staff-2', 'Để em hỗ trợ');
      await openStaff(tester, 'conv-group', openStaffDirect: (id) async {
        asked.add(id);
        return null;
      });
      final msg = backend.tenant('demo').messages['conv-group']!.last;
      await tester.tap(find.byKey(Key('senderAvatar-${msg.id}')));
      await settle(tester, frames: 8);
      expect(asked, ['staff-2']);
      expect(find.text('connect.chat.dm_failed'.tr()), findsOneWidget);
    });

    testWidgets('phía khách: bấm tên người gửi không làm gì, không báo lỗi', (tester) async {
      await setScreen(tester, width: 400, height: 900);
      final repo = ConnectServices.instance.customerChat;
      final conv = (await repo.listConversations()).firstWhere((c) => c.id == 'conv-group');
      final auth = TestAuth();
      await auth.addWalletSession(kTestSession);
      final be = ConnectChatThreadBackend(repository: repo, conversationId: conv.id, title: conv.title, selfId: 'cust-1', participants: conv.participants, isGroup: true);
      expect(be.canOpenSenderDirect('cust-2'), isFalse);
      await tester.pumpWidget(wrapApp(auth: auth, home: ChatThreadScreen(conversation: connectConversationToChat(conv), title: conv.title, backend: be)));
      await settle(tester, frames: 10);
      await tester.tap(find.byKey(const Key('senderName-m3')));
      await settle(tester);
      expect(find.text('Không mở được cuộc trò chuyện.'), findsNothing);
      expect(find.byType(ChatThreadScreen), findsOneWidget);
    });
  });

  group('#61 + dòng phụ đầu khung', () {
    test('dòng phụ như web: nhóm, đã giải tán, chưa mở link, đã khoá, chưa xác minh, khách hàng', () {
      const group = ConnectConversation(id: 'g', kind: ConnectConversationKind.group, title: 'G', participants: [MockConnectBackend.staffAn, MockConnectBackend.customerB]);
      const direct = ConnectConversation(id: 'd', kind: ConnectConversationKind.direct, title: 'D', participants: []);
      expect(connectStaffThreadSubtitle(group, null), 'Nhóm khách · 2 thành viên');
      expect(connectStaffThreadSubtitle(group.copyWith(dissolvedAt: DateTime(2026)), null), 'Nhóm khách · Đã giải tán');
      expect(connectStaffThreadSubtitle(direct, const ConnectCustomerInfo(id: 'c', displayName: 'C', pending: true)), 'Chưa mở link mời');
      expect(connectStaffThreadSubtitle(direct, const ConnectCustomerInfo(id: 'c', displayName: 'C', blocked: true, verified: true)), 'Đã khoá');
      expect(connectStaffThreadSubtitle(direct, const ConnectCustomerInfo(id: 'c', displayName: 'C')), 'Chưa xác minh SĐT');
      expect(connectStaffThreadSubtitle(direct, const ConnectCustomerInfo(id: 'c', displayName: 'C', verified: true)), 'Khách hàng');
    });

    testWidgets('đầu khung nhóm khách: ảnh nhóm qua API Connect + "Nhóm khách · n thành viên"; 1-1: trạng thái khách', (tester) async {
      final t = backend.tenant('demo');
      t.conversations['conv-group'] = t.conversations['conv-group']!.copyWith(avatarVersion: 3);
      t.inbox['conv-group'] = t.inbox['conv-group']!.copyWith(conversation: t.inbox['conv-group']!.conversation.copyWith(avatarVersion: 3));
      await openStaff(tester, 'conv-group');
      expect(find.byKey(const Key('connectHeaderAvatar')), findsOneWidget);
      expect(find.text('Nhóm khách · 4 thành viên'), findsOneWidget);
      final mapped = connectConversationToChat(t.inbox['conv-group']!.conversation);
      expect(mapped.avatarVersion, 3, reason: 'mapper chép phiên bản ảnh nhóm');
    });

    for (final w in [320.0, 480.0]) {
      testWidgets('1-1 ${w.toInt()}px chữ 1.3x: "Chưa xác minh SĐT" không tràn', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        await openStaff(tester, 'conv-direct', width: w);
        expect(tester.takeException(), isNull);
        expect(find.text('Chưa xác minh SĐT'), findsOneWidget);
      });
    }
  });

  test('mapper: hội thoại kênh khách giữ kind connect (ảnh mặc định không gọi API ảnh nhóm ERP)', () {
    final c = connectConversationToChat(const ConnectConversation(id: 'x', kind: ConnectConversationKind.group, title: 'X', participants: [], avatarVersion: 2));
    expect(c.kind, kConnectConversationKind);
    expect(c.avatarVersion, 2);
    expect(c, isA<ChatConversation>());
  });
}
