import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';
import 'package:power_quality_analysis/features/chat/presentation/screens/chat_thread_screen.dart';
import 'package:power_quality_analysis/features/connect/data/mock/mock_connect_backend.dart';
import 'package:power_quality_analysis/features/connect/personal/data/personal_contact_sync.dart';
import 'package:power_quality_analysis/features/connect/personal/data/personal_space_controller.dart';
import 'package:power_quality_analysis/features/connect/presentation/chat/connect_direct_info_screen.dart';
import 'package:power_quality_analysis/features/connect/presentation/chat/connect_group_info_screen.dart';
import 'package:power_quality_analysis/features/connect/presentation/shell/customer_shell.dart';

import 'connect_test_support.dart';
import 'fake_connect_server.dart';
import 'personal/todo_test_support.dart';
import 'personal_test_support.dart';

typedef PersonalTestEnv = ({MockConnectBackend backend, PersonalSpaceController controller, FakeConnectServer server});

/// Vỏ khách ERP Connect 02/01/2027 (mẫu của sếp): Trang chủ | Chat | Danh bạ | To do | Thêm; lịch / sự kiện / việc trong màn thông tin hội thoại.
void main() {
  connectTestSetUpAll();

  Future<({PersonalTestEnv env, FakeTodoServer todos})> pumpShell(WidgetTester tester, {double width = 360, double height = 860, CustomerTab tab = CustomerTab.home}) async {
    final backend = await setUpConnectEnv();
    final p = personalTestController(backend);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final todos = FakeTodoServer(p.server, [
      todoJson('t1', 'Nộp báo cáo', dueAt: vnDayIso(today), allDay: true),
      todoJson('t2', 'Mua bánh', conversationId: 'pg-lop', conversationTitle: 'Lớp 12A'),
    ]);
    p.server.reply('GET /api/connect/v1/personal/events', {
      'items': [
        {'id': 'evt-today', 'conversationId': 'pg-lop', 'title': 'Đá bóng', 'groupTitle': 'Lớp 12A', 'startAt': DateTime(today.year, today.month, today.day, 17).toUtc().toIso8601String()},
        {'id': 'evt-meet', 'conversationId': 'pg-lop', 'title': 'Gặp mặt lớp 12A', 'groupTitle': 'Lớp 12A', 'startAt': today.add(const Duration(days: 9)).toUtc().toIso8601String(), 'myRsvp': null},
      ],
    });
    p.server.reply('DELETE /api/connect/v1/personal/friends/pa-lan', {'ok': true});
    p.server.reply('POST /api/connect/v1/personal/blocks/pa-tuan', {'ok': true});
    p.server.reply('POST /api/connect/v1/personal/blocks/pa-lan', {'ok': true});
    PersonalContactBook.status = () async => PersonalBookAccess.denied;
    addTearDown(PersonalContactBook.reset);
    await setScreen(tester, width: width, height: height);
    final auth = TestAuth();
    await auth.addWalletSession(kTestSession);
    await tester.pumpWidget(wrapApp(auth: auth, home: CustomerShell(personal: p.controller, initialTab: tab)));
    await settle(tester, frames: 12);
    return (env: (backend: backend, controller: p.controller, server: p.server), todos: todos);
  }

  testWidgets('thanh dưới: Trang chủ | Chat | Danh bạ | To do | Thêm, chia đều, mỗi ô một vị trí icon connect.portal.tab.<key>', (tester) async {
    await pumpShell(tester, width: 320);
    const keys = ['home', 'chat', 'contacts', 'todo', 'more'];
    final nav = find.byKey(const Key('customerNav'));
    for (final label in ['Trang chủ', 'Chat', 'Danh bạ', 'To do', 'Thêm']) {
      expect(find.descendant(of: nav, matching: find.text(label)), findsOneWidget, reason: label);
    }
    final widths = [for (final k in keys) tester.getSize(find.byKey(Key('customerTab_$k'))).width];
    expect(widths.toSet().length, 1, reason: 'chia đều: $widths');
    final slots = {for (final w in tester.widgetList<BrandSlotIcon>(find.descendant(of: nav, matching: find.byType(BrandSlotIcon)))) w.slot};
    for (final k in keys) {
      expect(slots, contains('connect.portal.tab.$k'), reason: k);
    }
    expect(MobileIconSlots.shared, containsAll(['connect.portal.tab.home', 'connect.portal.tab.todo', 'connect.portal.tab.more']));
    expect(find.byKey(const Key('customerTab_settings')), findsNothing, reason: 'Cài đặt nằm trong Thêm');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Trang chủ: nút nhanh, Việc hôm nay (ô chọn để xong), Lịch hôm nay, Sự kiện sắp tới (RSVP), Gần đây; không có tin / bảng tin', (tester) async {
    final s = await pumpShell(tester, width: 320, height: 1400);
    expect(find.byKey(const Key('cxHome')), findsOneWidget, reason: 'mở đầu ở Trang chủ');
    expect(find.descendant(of: find.byKey(const Key('cxHomeBar')), matching: find.text('Công ty Demo')), findsOneWidget, reason: 'một doanh nghiệp: tên + logo công ty');
    expect(find.byKey(const Key('homeAvatar')), findsOneWidget);
    for (final id in ['chat', 'call', 'todo', 'calendar', 'more']) {
      expect(find.byKey(Key('homeQuick_$id')), findsOneWidget, reason: id);
    }
    for (final title in ['Việc hôm nay', 'Lịch hôm nay', 'Sự kiện sắp tới', 'Gần đây']) {
      expect(find.text(title), findsOneWidget, reason: title);
    }
    expect(find.textContaining('Bảng tin'), findsNothing);
    expect(find.byKey(const Key('homeTodo_t1')), findsOneWidget);
    expect(find.byKey(const Key('homeToday_evt-today')), findsOneWidget);
    expect(find.byKey(const Key('homeEvent_evt-meet')), findsOneWidget);
    expect(find.byKey(const Key('homeEvent_evt-today')), findsNothing, reason: 'việc hôm nay không lặp ở Sự kiện sắp tới');
    expect(find.byKey(const Key('homeRecent_demo/conv-direct')), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const Key('todoCheck_t1')));
    await settle(tester, frames: 8);
    expect(s.todos.calls('PATCH').single.body, {'done': true});
    expect(find.byKey(const Key('homeTodo_t1')), findsNothing);

    await tester.ensureVisible(find.byKey(const Key('homeRsvp_evt-meet_yes')));
    await tester.tap(find.byKey(const Key('homeRsvp_evt-meet_yes')));
    await settle(tester, frames: 8);
    expect(tester.widget<ChoiceChip>(find.byKey(const Key('homeRsvp_evt-meet_yes'))).selected, isTrue);

    await tester.ensureVisible(find.byKey(const Key('homeQuick_todo')));
    await tester.tap(find.byKey(const Key('homeQuick_todo')));
    await settle(tester, frames: 8);
    expect(find.byKey(const Key('cxTodo')), findsOneWidget);
    expect(find.byKey(const Key('todo_t2')), findsOneWidget);
  });

  testWidgets('Chat: thanh Zalo giữ nguyên + chip Tất cả | Nhóm | Kênh; không có Lịch / Nhật ký giữa danh sách', (tester) async {
    await pumpShell(tester, tab: CustomerTab.chat);
    expect(find.byKey(const Key('convSearch')), findsOneWidget);
    expect(find.byKey(const Key('cxScan')), findsOneWidget);
    expect(find.byKey(const Key('cxNewMenu')), findsOneWidget);
    expect(find.byKey(const Key('chipCalendar')), findsNothing);
    expect(find.byKey(const Key('chipDiary')), findsNothing);
    expect(find.byKey(const Key('thread_demo/conv-direct')), findsOneWidget);
    expect(find.byKey(const Key('thread_ca-nhan/pc-lan')), findsOneWidget);

    await tester.tap(find.byKey(const Key('chatFilter_1')));
    await settle(tester);
    expect(find.byKey(const Key('thread_ca-nhan/pg-lop')), findsOneWidget, reason: 'nhóm cá nhân');
    expect(find.byKey(const Key('thread_demo/conv-group')), findsOneWidget, reason: 'nhóm của doanh nghiệp');
    expect(find.byKey(const Key('thread_ca-nhan/pc-lan')), findsNothing);
    expect(find.byKey(const Key('thread_demo/conv-direct')), findsNothing);

    await tester.tap(find.byKey(const Key('chatFilter_2')));
    await settle(tester);
    expect(find.byKey(const Key('thread_demo/conv-direct')), findsOneWidget, reason: 'kênh doanh nghiệp');
    expect(find.byKey(const Key('thread_ca-nhan/pg-lop')), findsNothing);
    expect(find.byKey(const Key('thread_ca-nhan/pc-lan')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Danh bạ › Bạn bè: Nhắn tin / menu (Đặt tên gợi nhớ, Xoá kết nối có hỏi lại, Chặn); Nhóm: nhóm cá nhân + Tạo nhóm', (tester) async {
    final s = await pumpShell(tester, width: 320, tab: CustomerTab.contacts);
    for (final label in ['Bạn bè', 'Nhóm', 'Danh bạ máy']) {
      expect(find.descendant(of: find.byKey(const Key('contactsSegments')), matching: find.text(label)), findsOneWidget, reason: label);
    }
    expect(find.byKey(const Key('contactChat_pa-lan')), findsOneWidget);
    expect(find.byKey(const Key('contactMenu_pa-lan')), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const Key('contactMenu_pa-lan')));
    await settle(tester);
    expect(find.text('Xoá kết nối'), findsOneWidget);
    await tester.tap(find.byKey(const Key('contactMenuRemove')));
    await settle(tester);
    expect(find.byKey(const Key('confirmUnfriend')), findsOneWidget, reason: 'hỏi lại trước khi xoá');
    await tester.tap(find.byKey(const Key('confirmUnfriend')));
    await settle(tester, frames: 8);
    expect(s.env.server.requests.any((r) => r.method == 'DELETE' && r.path.endsWith('/personal/friends/pa-lan')), isTrue);

    await tester.tap(find.byKey(const Key('contactMenu_pa-tuan')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('contactMenuBlock')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('confirmBlock')));
    await settle(tester, frames: 8);
    expect(s.env.server.requests.any((r) => r.method == 'POST' && r.path.endsWith('/personal/blocks/pa-tuan')), isTrue);

    await tester.tap(find.byKey(const Key('contactMenu_pa-lan')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('contactMenuAlias')));
    await settle(tester);
    await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), 'Lan lớp 12');
    await tester.tap(find.text('Lưu'));
    await settle(tester, frames: 10);
    expect(s.env.backend.tenant('ca-nhan').conversations['pc-lan']!.alias, 'Lan lớp 12');

    await tester.tap(find.byKey(const Key('cxSegment_1')));
    await settle(tester);
    expect(find.byKey(const Key('contactsCreateGroup')), findsOneWidget);
    expect(find.byKey(const Key('groupRow_pg-lop')), findsOneWidget);
    await tester.tap(find.byKey(const Key('groupRow_pg-lop')));
    await settle(tester, frames: 12);
    expect(find.byType(ChatThreadScreen), findsOneWidget);
  });

  testWidgets('Thêm: Lịch, Cuộc gọi, Doanh nghiệp, Cài đặt (trang có nút quay lại), Đăng xuất; không có Nhật ký khi máy chủ tắt', (tester) async {
    await pumpShell(tester, width: 320, tab: CustomerTab.more);
    for (final k in ['moreProfile', 'moreCalendar', 'moreCalls', 'moreCompanies', 'moreSettings', 'logoutButton']) {
      expect(find.byKey(Key(k)), findsOneWidget, reason: k);
    }
    expect(find.byKey(const Key('moreDiary')), findsNothing, reason: 'diaryEnabled mặc định tắt');
    await tester.tap(find.byKey(const Key('moreSettings')));
    await settle(tester, frames: 8);
    expect(find.byKey(const Key('cxSettings')), findsOneWidget);
    expect(find.byKey(const Key('cxSet_notify')), findsOneWidget);
    await tester.tap(find.byKey(const Key('cxBack')).last);
    await settle(tester, frames: 10);
    await tester.tap(find.byKey(const Key('moreCalls')));
    await settle(tester, frames: 8);
    expect(find.byKey(const Key('cxCallsBar')), findsOneWidget);
    await tester.tap(find.byKey(const Key('cxBack')).last);
    await settle(tester, frames: 10);
    await tester.tap(find.byKey(const Key('moreCompanies')));
    await settle(tester, frames: 8);
    expect(find.text('Công ty Demo'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('màn thông tin nhóm cá nhân: Việc cần làm, Lịch (sự kiện của nhóm), thành viên, tệp, rời nhóm', (tester) async {
    await pumpShell(tester, width: 360, height: 2400, tab: CustomerTab.chat);
    await tester.tap(find.byKey(const Key('thread_ca-nhan/pg-lop')));
    await settle(tester, frames: 12);
    await tester.tap(find.byKey(const Key('chatThreadHeader')));
    await settle(tester, frames: 12);
    expect(find.byType(ConnectGroupInfoScreen), findsOneWidget);
    expect(find.byKey(const Key('chatTodos')), findsOneWidget);
    expect(find.byKey(const Key('todo_t2')), findsOneWidget, reason: 'việc của nhóm này');
    expect(find.byKey(const Key('groupEventsInfo')), findsOneWidget, reason: 'lịch, sự kiện trong màn thông tin');
    expect(find.byKey(const Key('eventCard_evt-meet')), findsOneWidget);
    expect(find.byKey(const Key('groupMembers-toggle')), findsOneWidget);
    expect(find.byKey(const Key('leaveGroupButton')), findsOneWidget);
    expect(find.byKey(const Key('infoGroupCalendar')), findsNothing, reason: 'không lặp dòng "Lịch nhóm & sự kiện"');
    expect(tester.takeException(), isNull);
  });

  testWidgets('màn thông tin chat 1-1 người quen: Việc cần làm, tên gợi nhớ, Chặn (hỏi lại)', (tester) async {
    final s = await pumpShell(tester, width: 360, height: 1800, tab: CustomerTab.chat);
    await tester.tap(find.byKey(const Key('thread_ca-nhan/pc-lan')));
    await settle(tester, frames: 12);
    await tester.tap(find.byKey(const Key('chatThreadHeader')));
    await settle(tester, frames: 12);
    expect(find.byType(ConnectDirectInfoScreen), findsOneWidget);
    expect(find.byKey(const Key('chatTodos')), findsOneWidget);
    expect(find.byKey(const Key('chatTodoAdd')), findsOneWidget);
    expect(find.byKey(const Key('infoAlias')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('infoBlock')));
    await tester.tap(find.byKey(const Key('infoBlock')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('confirmBlock')));
    await settle(tester, frames: 8);
    expect(s.env.server.requests.any((r) => r.method == 'POST' && r.path.endsWith('/personal/blocks/pa-lan')), isTrue);
    expect(tester.takeException(), isNull);
  });
}
