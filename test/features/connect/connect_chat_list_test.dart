import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/data/models/chat_models.dart';
import 'package:power_quality_analysis/features/chat/presentation/screens/chat_thread_screen.dart';
import 'package:power_quality_analysis/features/chat/presentation/thread/chat_list_entries.dart';
import 'package:power_quality_analysis/features/chat/presentation/widgets/components/chat_internal_view.dart';
import 'package:power_quality_analysis/features/connect/data/connect_inbox_access.dart';
import 'package:power_quality_analysis/features/connect/data/mock/mock_connect_backend.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_models.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_phone.dart';

import 'connect_test_support.dart';

/// Tab chat "Nội bộ": khách CỦA MÌNH (SVN Connect) xen theo thời gian, nhãn "Khách", nút "Mời khách" trên thanh tìm; người chỉ có quyền mời khách
/// (không có tab Khách hàng) vẫn chat được với khách mình mời. Đồng bộ web (danh sách Tin nhắn của khung chat).
void main() {
  connectTestSetUpAll();
  late MockConnectBackend backend;

  setUp(() async {
    backend = await setUpConnectEnv();
    ConnectInboxAccess.resetCache();
  });

  ConnectInboxItem customer(String id, {DateTime? at, bool pending = false}) => ConnectInboxItem(
    conversation: ConnectConversation(id: id, kind: ConnectConversationKind.direct, title: 'Khách $id', participants: const [], lastMessageAt: at),
    status: ConnectInboxStatus.open,
    customer: ConnectCustomerInfo(id: 'c-$id', displayName: 'Khách $id', pending: pending, joinedAt: DateTime.utc(2026, 12, 1)),
  );
  ChatConversation internal(String id, String at, {String? pinnedAt}) => ChatConversation(id: id, kind: 'direct', title: id, createdAt: '2026-11-01T00:00:00Z', lastMessageAt: at, pinnedAt: pinnedAt);

  test('xếp chung: cuộc nội bộ đã ghim đứng đầu, còn lại theo tin mới nhất; đang tìm thì khách nối sau', () {
    final rows = mergeChatListEntries(
      [internal('ghim', '2026-11-02T00:00:00Z', pinnedAt: '2026-12-01T00:00:00Z'), internal('moi', '2026-12-10T00:00:00Z'), internal('cu', '2026-12-02T00:00:00Z')],
      [customer('k1', at: DateTime.utc(2026, 12, 5)), customer('k2')],
    );
    String key(ChatListEntry e) => switch (e) {
      InternalChatEntry(:final conversation) => conversation.id,
      CustomerChatEntry(:final item) => 'k:${item.conversation.id}',
    };
    expect(rows.map(key).toList(), ['ghim', 'moi', 'k:k1', 'cu', 'k:k2']);
    expect(mergeChatListEntries([internal('a', '2026-12-01T00:00:00Z')], [customer('k1', at: DateTime.utc(2026, 12, 9))], byTime: false).map(key).toList(), ['a', 'k:k1']);
  });

  test('SĐT cùng luật với máy chủ: nhận 0/+84/84, chặn số sai; hiện kiểu 0912 345 678', () {
    expect(connectPhoneE164('0912 345 678'), '+84912345678');
    expect(connectPhoneE164('+84 912.345.678'), '+84912345678');
    expect(connectPhoneE164('84912345678'), '+84912345678');
    expect(connectPhoneE164('0212345678'), isNull);
    expect(connectPhoneE164('12345'), isNull);
    expect(connectPhoneLabel('+84912345678'), '0912 345 678');
  });

  testWidgets('chỉ có quyền mời khách: khách của mình hiện trong tab Nội bộ (nhãn Khách), có nút Mời khách; bấm dòng mở khung chat với khách', (tester) async {
    await setScreen(tester, width: 390, height: 900);
    final auth = TestAuth(staff: true, grants: {'connect.invite.manage'});
    await tester.pumpWidget(wrapApp(auth: auth, home: const Scaffold(body: ChatInternalView())));
    await settle(tester, frames: 10);
    expect(backend.calls, containsAll(['inbox.chatEnabled', 'inbox.chatList']));
    expect(find.byKey(const Key('chatInviteCustomerButton')), findsOneWidget);
    final row = find.byKey(const Key('connectChatRow_conv-direct'));
    expect(row, findsOneWidget);
    expect(find.descendant(of: row, matching: find.text('Khách')), findsOneWidget);
    expect(find.descendant(of: row, matching: find.text('Bạn: Chào chị, anh gửi báo giá trong chiều nay nhé.')), findsOneWidget);
    expect(find.byKey(const Key('connectChatRow_conv-group')), findsNothing, reason: 'nhóm khách vẫn ở màn Khách hàng');
    await tester.tap(row);
    await settle(tester, frames: 10);
    expect(find.byType(ChatThreadScreen), findsOneWidget);
  });

  testWidgets('Mời khách từ tab Nội bộ: nhập SĐT -> QR; khách mới hiện ngay trong danh sách (chưa mở link)', (tester) async {
    await setScreen(tester, width: 390, height: 900);
    backend.zaloAutoAvailable = false;
    final auth = TestAuth(staff: true, grants: {'connect.invite.manage'});
    await tester.pumpWidget(wrapApp(auth: auth, home: const Scaffold(body: ChatInternalView())));
    await settle(tester, frames: 10);
    await tester.tap(find.byKey(const Key('chatInviteCustomerButton')));
    await settle(tester);
    await tester.enterText(find.byKey(const Key('invitePhone')), '0933 222 111');
    await tester.tap(find.byKey(const Key('inviteCreate')));
    await settle(tester, frames: 10);
    expect(find.byKey(const Key('inviteQr')), findsOneWidget);
    await tester.tap(find.byKey(const Key('inviteQrClose')));
    await settle(tester, frames: 10);
    final created = backend.tenant('demo').inbox.values.last;
    final row = find.byKey(Key('connectChatRow_${created.conversation.id}'));
    expect(row, findsOneWidget);
    expect(find.descendant(of: row, matching: find.text('0933 222 111')), findsOneWidget);
    expect(find.descendant(of: row, matching: find.text('Chưa mở link mời')), findsOneWidget);
  });

  for (final width in [320.0, 600.0]) {
    testWidgets('không tràn ở ${width.toInt()}px (thanh tìm có thêm nút Mời khách, dòng khách tên dài)', (tester) async {
      await setScreen(tester, width: width, height: 800);
      final t = backend.tenant('demo');
      final item = t.inbox['conv-direct']!;
      t.inbox['conv-direct'] = item.copyWith(conversation: item.conversation.copyWith(title: 'Công ty TNHH Thương mại Dịch vụ Kỹ thuật Năng lượng Rất Dài'));
      final auth = TestAuth(staff: true, grants: {'connect.inbox.view', 'connect.invite.manage'});
      await tester.pumpWidget(wrapApp(auth: auth, home: const Scaffold(body: ChatInternalView())));
      await settle(tester, frames: 10);
      expect(find.byKey(const Key('chatInviteCustomerButton')), findsOneWidget);
      expect(find.byKey(const Key('connectChatRow_conv-direct')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('không có quyền Connect: không gọi máy chủ, không có dòng khách hay nút mời', (tester) async {
    await setScreen(tester, width: 390, height: 900);
    final auth = TestAuth(staff: true, grants: const {});
    await tester.pumpWidget(wrapApp(auth: auth, home: const Scaffold(body: ChatInternalView())));
    await settle(tester, frames: 10);
    expect(backend.calls.where((c) => c.startsWith('inbox.')), isEmpty);
    expect(find.byKey(const Key('chatInviteCustomerButton')), findsNothing);
    expect(find.byKey(const Key('connectChatRow_conv-direct')), findsNothing);
  });

  testWidgets('công ty chưa bật tính năng: ẩn hết dù có quyền', (tester) async {
    await setScreen(tester, width: 390, height: 900);
    backend.featureEnabled = false;
    final auth = TestAuth(staff: true, grants: {'connect.inbox.view', 'connect.invite.manage'});
    await tester.pumpWidget(wrapApp(auth: auth, home: const Scaffold(body: ChatInternalView())));
    await settle(tester, frames: 10);
    expect(find.byKey(const Key('chatInviteCustomerButton')), findsNothing);
    expect(find.byKey(const Key('connectChatRow_conv-direct')), findsNothing);
    expect(backend.calls, isNot(contains('inbox.chatList')));
  });
}
