import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/presentation/screens/chat_thread_screen.dart';
import 'package:power_quality_analysis/features/connect/data/mock/mock_connect_backend.dart';
import 'package:power_quality_analysis/features/connect/personal/data/personal_contact_sync.dart';
import 'package:power_quality_analysis/features/connect/personal/data/personal_space_controller.dart';
import 'package:power_quality_analysis/features/connect/personal/presentation/personal_calendar.dart';
import 'package:power_quality_analysis/features/connect/presentation/chat/connect_direct_info_screen.dart';
import 'package:power_quality_analysis/features/connect/presentation/chat/connect_group_info_screen.dart';
import 'package:power_quality_analysis/features/connect/presentation/shell/customer_shell.dart';
import 'package:power_quality_analysis/features/connect/personal/presentation/personal_sheets.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_models.dart';

import 'connect_test_support.dart';
import 'fake_connect_server.dart';
import 'personal_test_support.dart';

typedef PersonalTestEnv = ({MockConnectBackend backend, PersonalSpaceController controller, FakeConnectServer server});

/// Vỏ khách ERP Connect 02/01/2027, như Zalo: Chat | Danh bạ | Cài đặt; lịch / sự kiện nhóm trong màn thông tin hội thoại; Cài đặt như tab
/// "Cá nhân" của Zalo (Lịch, Cuộc gọi, Doanh nghiệp, cài đặt, Đăng xuất).
void main() {
  connectTestSetUpAll();

  Future<PersonalTestEnv> pumpShell(WidgetTester tester, {double width = 360, double height = 860, Map<String, dynamic>? settings}) async {
    final backend = await setUpConnectEnv();
    final p = personalTestController(backend);
    if (settings != null) p.server.reply('POST /api/connect/v1/personal/session', {...personalSessionJson(), 'settings': settings});
    p.server.reply('GET /api/connect/v1/personal/events', {
      'items': [
        {'id': 'evt-meet', 'conversationId': 'pg-lop', 'title': 'Gặp mặt lớp 12A', 'groupTitle': 'Lớp 12A', 'startAt': DateTime.now().add(const Duration(days: 9)).toUtc().toIso8601String()},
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
    await tester.pumpWidget(wrapApp(auth: auth, home: CustomerShell(personal: p.controller)));
    await settle(tester, frames: 12);
    return (backend: backend, controller: p.controller, server: p.server);
  }

  testWidgets('thanh dưới như Zalo: Chat | Danh bạ | Cài đặt, mở đầu ở Chat; không có Trang chủ / To do / Thêm', (tester) async {
    await pumpShell(tester, width: 320);
    final nav = find.byKey(const Key('customerNav'));
    for (final label in ['Chat', 'Danh bạ', 'Cài đặt']) {
      expect(find.descendant(of: nav, matching: find.text(label)), findsOneWidget, reason: label);
    }
    for (final k in ['home', 'todo', 'more']) {
      expect(find.byKey(Key('customerTab_$k')), findsNothing, reason: k);
    }
    expect(find.byKey(const Key('convSearch')), findsOneWidget, reason: 'mở đầu ở Chat');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Chat: thanh Zalo giữ nguyên + chip Tất cả | Nhóm | Kênh; không có Lịch / Nhật ký giữa danh sách', (tester) async {
    await pumpShell(tester);
    expect(find.byKey(const Key('convSearch')), findsOneWidget);
    expect(find.byKey(const Key('cxScan')), findsOneWidget);
    expect(find.byKey(const Key('cxNewMenu')), findsOneWidget);
    expect(find.byKey(const Key('chipCalendar')), findsNothing);
    expect(find.byKey(const Key('chipDiary')), findsNothing);
    expect(find.byKey(const Key('thread_demo/conv-direct')), findsOneWidget);
    expect(find.byKey(const Key('thread_ca-nhan/pc-lan')), findsOneWidget);
    // Hội thoại của doanh nghiệp có nhãn nhỏ tên công ty; chat người quen không có.
    expect(find.descendant(of: find.byKey(const Key('threadCompany_demo/conv-direct')), matching: find.text('Công ty Demo')), findsOneWidget);
    expect(find.byKey(const Key('threadCompany_ca-nhan/pc-lan')), findsNothing);
    // Chip canh trái như Zalo.
    expect(tester.getTopLeft(find.byKey(const Key('chatFilter_0'))).dx, lessThan(20));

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
    final s = await pumpShell(tester, width: 320);
    await tester.tap(find.byKey(const Key('customerTab_contacts')));
    await settle(tester, frames: 8);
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
    expect(s.server.requests.any((r) => r.method == 'DELETE' && r.path.endsWith('/personal/friends/pa-lan')), isTrue);

    await tester.tap(find.byKey(const Key('contactMenu_pa-tuan')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('contactMenuBlock')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('confirmBlock')));
    await settle(tester, frames: 8);
    expect(s.server.requests.any((r) => r.method == 'POST' && r.path.endsWith('/personal/blocks/pa-tuan')), isTrue);

    await tester.tap(find.byKey(const Key('contactMenu_pa-lan')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('contactMenuAlias')));
    await settle(tester);
    await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), 'Lan lớp 12');
    await tester.tap(find.text('Lưu'));
    await settle(tester, frames: 10);
    expect(s.backend.tenant('ca-nhan').conversations['pc-lan']!.alias, 'Lan lớp 12');

    await tester.tap(find.byKey(const Key('cxSegment_1')));
    await settle(tester);
    expect(find.byKey(const Key('contactsCreateGroup')), findsOneWidget);
    expect(find.byKey(const Key('groupRow_pg-lop')), findsOneWidget);
    await tester.tap(find.byKey(const Key('groupRow_pg-lop')));
    await settle(tester, frames: 12);
    expect(find.byType(ChatThreadScreen), findsOneWidget);
  });

  testWidgets('Cài đặt như tab "Cá nhân" của Zalo: ảnh + tên (đổi ảnh), Lịch, Cuộc gọi, Doanh nghiệp, cài đặt, Đăng xuất; không Nhật ký khi tắt', (tester) async {
    await pumpShell(tester, width: 320, height: 1200);
    await tester.tap(find.byKey(const Key('customerTab_settings')));
    await settle(tester, frames: 8);
    for (final k in ['cxSettingsAvatarEdit', 'cxSettingsName', 'cxSet_calendar', 'cxSet_callLog', 'cxSet_companies', 'cxSet_profile', 'cxSet_notify', 'logoutButton']) {
      expect(find.byKey(Key(k)), findsOneWidget, reason: k);
    }
    expect(find.byKey(const Key('cxSet_diary')), findsNothing, reason: 'Nhật ký cũ đã bỏ');
    expect(find.byKey(const Key('cxSet_myProfile')), findsNothing, reason: 'Nhật ký tắt: không có trang cá nhân');
    double y(String k) => tester.getTopLeft(find.byKey(Key(k))).dy;
    expect(y('cxSet_calendar'), lessThan(y('cxSet_callLog')));
    expect(y('cxSet_callLog'), lessThan(y('cxSet_companies')));
    expect(y('cxSet_companies'), lessThan(y('cxSet_profile')), reason: 'Lịch, Cuộc gọi, Doanh nghiệp trước các mục cài đặt');
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const Key('cxSet_callLog')));
    await settle(tester, frames: 8);
    expect(find.byKey(const Key('cxCallsBar')), findsOneWidget);
    await tester.tap(find.byKey(const Key('cxBack')).last);
    await settle(tester, frames: 10);
    await tester.tap(find.byKey(const Key('cxSet_calendar')));
    await settle(tester, frames: 10);
    expect(find.byType(PersonalCalendar), findsOneWidget);
    expect(find.byKey(const Key('personalCalendarBar')), findsOneWidget, reason: 'thanh trên như các màn khách');
    expect(find.byKey(const Key('event_evt-meet')), findsOneWidget, reason: 'lịch cá nhân đầy đủ');
    expect(find.textContaining(RegExp('[\u{1F300}-\u{1FAFF}]', unicode: true)), findsNothing, reason: 'không emoji');
  });

  testWidgets('Nhật ký bật (socialEnabled): Cài đặt có dòng "Trang cá nhân"; Nhật ký cũ (diaryEnabled) không còn lối vào', (tester) async {
    await pumpShell(tester, settings: {'callsEnabled': false, 'filesAutoDelete': false, 'diaryEnabled': true, 'socialEnabled': true});
    await tester.tap(find.byKey(const Key('customerTab_settings')));
    await settle(tester, frames: 8);
    expect(find.byKey(const Key('cxSet_myProfile')), findsOneWidget);
    expect(find.byKey(const Key('cxSet_diary')), findsNothing);
  });

  testWidgets('màn thông tin nhóm cá nhân: Lịch (sự kiện của nhóm), thành viên, tệp, rời nhóm; không lặp dòng "Lịch nhóm & sự kiện"', (tester) async {
    await pumpShell(tester, width: 360, height: 2400);
    await tester.tap(find.byKey(const Key('thread_ca-nhan/pg-lop')));
    await settle(tester, frames: 12);
    await tester.tap(find.byKey(const Key('chatThreadHeader')));
    await settle(tester, frames: 12);
    expect(find.byType(ConnectGroupInfoScreen), findsOneWidget);
    expect(find.byKey(const Key('groupEventsInfo')), findsOneWidget, reason: 'lịch, sự kiện trong màn thông tin');
    expect(find.byKey(const Key('groupEvent_evt-meet')), findsOneWidget, reason: 'dòng gọn');
    expect(find.byKey(const Key('eventCard_evt-meet')), findsNothing, reason: 'không còn thẻ to trong màn thông tin');
    expect(find.textContaining('Chưa trả lời', findRichText: true), findsWidgets, reason: 'trạng thái trả lời của mình');
    expect(find.byKey(const Key('groupEventCreate')), findsOneWidget);
    final title = tester.widget<RichText>(find.descendant(of: find.byType(AppBar).last, matching: find.byType(RichText)).last);
    expect(title.text.style?.color, isNotNull, reason: 'tiêu đề có màu (không trắng trên nền trắng)');
    expect(find.byKey(const Key('groupMembers-toggle')), findsOneWidget);
    expect(find.byKey(const Key('infoMedia')), findsOneWidget);
    expect(find.byKey(const Key('leaveGroupButton')), findsOneWidget);
    expect(find.byKey(const Key('infoGroupCalendar')), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const Key('groupEvent_evt-meet')));
    await settle(tester, frames: 10);
    expect(find.byKey(const Key('eventCard_evt-meet')), findsOneWidget, reason: 'bấm mở chi tiết');
    await tester.tap(find.byKey(const Key('eventRsvp_evt-meet_yes')));
    await settle(tester, frames: 8);
    await tester.tap(find.byKey(const Key('w3Back')));
    await settle(tester, frames: 10);
    expect(tester.widget<Text>(find.byKey(const Key('groupEventMine_evt-meet'))).textSpan!.toPlainText(), contains('Tham gia'), reason: 'dòng cập nhật trạng thái trả lời');
  });

  testWidgets('màn thông tin chat 1-1 người quen: tên gợi nhớ, tệp, Chặn (hỏi lại)', (tester) async {
    final s = await pumpShell(tester, width: 360, height: 1800);
    await tester.tap(find.byKey(const Key('thread_ca-nhan/pc-lan')));
    await settle(tester, frames: 12);
    await tester.tap(find.byKey(const Key('chatThreadHeader')));
    await settle(tester, frames: 12);
    expect(find.byType(ConnectDirectInfoScreen), findsOneWidget);
    expect(find.byKey(const Key('directAlias')), findsOneWidget, reason: 'bút cạnh tên');
    expect(find.byKey(const Key('infoAlias')), findsNothing, reason: 'không lặp dòng "Đặt tên gợi nhớ"');
    expect(find.byKey(const Key('infoMedia')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('infoBlock')));
    await tester.tap(find.byKey(const Key('infoBlock')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('confirmBlock')));
    await settle(tester, frames: 8);
    expect(s.server.requests.any((r) => r.method == 'POST' && r.path.endsWith('/personal/blocks/pa-lan')), isTrue);
    expect(tester.takeException(), isNull);
  });

  // ---- Khung chat + màn Tuỳ chọn kiểu Zalo (02/01/2027) ----

  bool keyStarts(Widget w, String prefix) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith(prefix);

  testWidgets('khung chat khách kiểu Zalo: quay lại, Tuỳ chọn thay ⋯; không ⋯ cạnh tin; 1-1 không tên người gửi; giờ ở tin cuối cụm', (tester) async {
    final backend = await setUpConnectEnv();
    final t = backend.tenant('demo');
    final base = t.messages['conv-direct']!.last.createdAt;
    t.messages['conv-direct']!.addAll([
      ConnectMessage(id: 'm2b', conversationId: 'conv-direct', senderId: MockConnectBackend.staffId, body: 'Báo giá gồm 3 mục.', createdAt: base.add(const Duration(minutes: 1))),
      ConnectMessage(id: 'm2c', conversationId: 'conv-direct', senderId: MockConnectBackend.staffId, body: 'Chị xem giúp anh nhé.', createdAt: base.add(const Duration(minutes: 2))),
    ]);
    await setScreen(tester, width: 360, height: 800);
    final auth = TestAuth();
    await auth.addWalletSession(kTestSession);
    await tester.pumpWidget(wrapApp(auth: auth, home: const CustomerShell()));
    await settle(tester, frames: 10);
    await tester.tap(find.byKey(const Key('thread_demo/conv-direct')));
    await settle(tester, frames: 12);

    expect(find.byKey(const Key('chatThreadBack')), findsOneWidget);
    expect(find.byKey(const Key('chatThreadOptions')), findsOneWidget);
    expect(find.byKey(const Key('chatToolsMenu')), findsNothing);
    expect(find.byWidgetPredicate((w) => keyStarts(w, 'msgMore-')), findsNothing, reason: 'không nút ⋯ cạnh tin (nhấn giữ mở menu)');
    expect(find.byWidgetPredicate((w) => keyStarts(w, 'senderName-')), findsNothing, reason: 'chat 1-1 không hiện tên người gửi');
    // Cụm 3 tin liền nhau của nhân viên: giờ chỉ ở tin cuối; tin của mình trước đó (cách xa) vẫn có giờ.
    expect(find.byKey(const Key('msgTime-m2')), findsNothing);
    expect(find.byKey(const Key('msgTime-m2b')), findsNothing);
    expect(find.byKey(const Key('msgTime-m2c')), findsOneWidget);
    expect(find.byKey(const Key('msgTime-m1')), findsOneWidget);

    // Nhấn giữ vẫn mở menu tin.
    await tester.longPress(find.text('Chị xem giúp anh nhé.'));
    await settle(tester);
    expect(find.byKey(const Key('msgMenu-reply')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ô soạn kiểu Zalo: trống = cảm xúc · "Tin nhắn" · ⋯ · mic · ảnh; có chữ = nút gửi', (tester) async {
    await setUpConnectEnv();
    await setScreen(tester, width: 320, height: 760);
    final auth = TestAuth();
    await auth.addWalletSession(kTestSession);
    await tester.pumpWidget(wrapApp(auth: auth, home: const CustomerShell()));
    await settle(tester, frames: 10);
    await tester.tap(find.byKey(const Key('thread_demo/conv-direct')));
    await settle(tester, frames: 12);

    expect(find.byKey(const Key('chatComposerEmoji')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('chatComposerField')), matching: find.text('Tin nhắn')), findsOneWidget);
    expect(find.byKey(const Key('chatComposerMore')), findsOneWidget);
    expect(find.byKey(const Key('chatVoiceMic')), findsOneWidget);
    expect(find.byKey(const Key('chatComposerImage')), findsOneWidget);
    expect(find.byKey(const Key('chatComposerSend')), findsNothing);
    final fieldLeft = tester.getTopLeft(find.byKey(const Key('chatComposerField'))).dx;
    expect(tester.getTopLeft(find.byKey(const Key('chatComposerEmoji'))).dx, lessThan(fieldLeft), reason: 'cảm xúc bên trái ô');

    await tester.enterText(find.byKey(const Key('chatComposerField')), 'Dạ em cảm ơn');
    await settle(tester);
    expect(find.byKey(const Key('chatComposerSend')), findsOneWidget);
    expect(find.byKey(const Key('chatComposerMore')), findsNothing);
    expect(find.byKey(const Key('chatComposerImage')), findsNothing);
    await tester.tap(find.byKey(const Key('chatComposerSend')));
    await settle(tester, frames: 10);
    expect(find.text('Dạ em cảm ơn'), findsWidgets);
    expect(find.byKey(const Key('chatComposerSend')), findsNothing, reason: 'gửi xong ô trống lại');

    await tester.tap(find.byKey(const Key('chatComposerMore')));
    await settle(tester);
    expect(find.text('Tệp'), findsOneWidget, reason: '⋯ mở khay ảnh, tệp, vị trí…');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Tuỳ chọn 1-1 với doanh nghiệp: ảnh + tên (bút), Tìm tin nhắn · Tắt thông báo · Ghim, Ảnh/file/link, vùng đỏ cuối', (tester) async {
    await setUpConnectEnv();
    await setScreen(tester, width: 360, height: 1400);
    final auth = TestAuth();
    await auth.addWalletSession(kTestSession);
    await tester.pumpWidget(wrapApp(auth: auth, home: const CustomerShell()));
    await settle(tester, frames: 10);
    await tester.tap(find.byKey(const Key('thread_demo/conv-direct')));
    await settle(tester, frames: 12);
    await tester.tap(find.byKey(const Key('chatThreadOptions')));
    await settle(tester, frames: 12);

    expect(find.byType(ConnectDirectInfoScreen), findsOneWidget);
    expect(find.descendant(of: find.byType(AppBar).last, matching: find.text('Tuỳ chọn')), findsOneWidget);
    expect(find.byKey(const Key('directAlias')), findsOneWidget, reason: 'bút sửa tên gợi nhớ');
    final quick = [for (final k in ['quickSearch', 'quickMute', 'quickPin']) tester.getTopLeft(find.byKey(Key(k)))];
    expect(quick[0].dy, quick[1].dy, reason: 'một hàng nút tròn');
    expect(quick[0].dx, lessThan(quick[1].dx));
    expect(quick[1].dx, lessThan(quick[2].dx));
    expect(find.byKey(const Key('infoMedia')), findsOneWidget);
    expect(find.byKey(const Key('infoCreateGroup')), findsNothing, reason: 'doanh nghiệp: không tạo nhóm cá nhân');
    final danger = find.byKey(const Key('infoDanger'));
    expect(find.descendant(of: danger, matching: find.byKey(const Key('infoClear'))), findsOneWidget);
    expect(find.descendant(of: danger, matching: find.byKey(const Key('infoDelete'))), findsOneWidget);
    expect(tester.getTopLeft(danger).dy, greaterThan(tester.getTopLeft(find.byKey(const Key('infoMedia'))).dy), reason: 'vùng đỏ ở cuối');

    // "Tìm tin nhắn" đóng màn Tuỳ chọn, mở ô tìm của khung chat.
    await tester.tap(find.byKey(const Key('quickSearch')));
    await settle(tester, frames: 12);
    expect(find.byType(ConnectDirectInfoScreen), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Tuỳ chọn 1-1 người quen: Tạo nhóm với <tên>, Chặn trong vùng đỏ', (tester) async {
    await pumpShell(tester, width: 360, height: 1600);
    await tester.tap(find.byKey(const Key('thread_ca-nhan/pc-lan')));
    await settle(tester, frames: 12);
    expect(find.byKey(const Key('chatThreadOptions')), findsOneWidget, reason: 'chat người quen cũng kiểu Zalo');
    expect(find.byWidgetPredicate((w) => keyStarts(w, 'msgMore-')), findsNothing);
    await tester.tap(find.byKey(const Key('chatThreadOptions')));
    await settle(tester, frames: 12);
    expect(find.byType(ConnectDirectInfoScreen), findsOneWidget);
    expect(find.byKey(const Key('infoCreateGroup')), findsOneWidget);
    expect(find.textContaining('Tạo nhóm với'), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('infoDanger')), matching: find.byKey(const Key('infoBlock'))), findsOneWidget);

    await tester.tap(find.byKey(const Key('infoCreateGroup')));
    await settle(tester, frames: 8);
    expect(find.byType(CreatePersonalGroupSheet), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Tuỳ chọn nhóm: nút tròn (Tìm, Tắt thông báo, Ghim), Ảnh/file/link, Lịch nhóm, Thành viên; Rời nhóm trong vùng đỏ', (tester) async {
    await pumpShell(tester, width: 360, height: 2400);
    await tester.tap(find.byKey(const Key('thread_ca-nhan/pg-lop')));
    await settle(tester, frames: 12);
    expect(find.byKey(const Key('chatToolsMenu')), findsNothing);
    await tester.tap(find.byKey(const Key('chatThreadOptions')));
    await settle(tester, frames: 12);
    expect(find.byType(ConnectGroupInfoScreen), findsOneWidget);
    expect(find.descendant(of: find.byType(AppBar).last, matching: find.text('Tuỳ chọn')), findsOneWidget);
    for (final k in ['quickSearch', 'quickMute', 'quickPin', 'infoMedia', 'groupEventsInfo', 'groupMembers-toggle']) {
      expect(find.byKey(Key(k)), findsOneWidget, reason: k);
    }
    expect(find.descendant(of: find.byKey(const Key('infoDanger')), matching: find.byKey(const Key('leaveGroupButton'))), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
