import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/features/call/domain/meeting_api.dart';
import 'package:power_quality_analysis/features/call/domain/meeting_logic.dart';
import 'package:power_quality_analysis/features/call/presentation/screens/meeting_hub_screen.dart';
import 'package:power_quality_analysis/features/notifications/data/services/notification_router.dart';
import 'package:power_quality_analysis/services/deep_link_service.dart';

class _Api implements MeetingApi {
  _Api(this.items);
  List<MeetingInfo> items;
  final deleted = <String>[];
  final created = <String>[];
  final guestCalls = <String>[];
  bool? lastAllowGuests;

  @override
  Future<MeetingInfo> create({required String title, DateTime? scheduledAt, String? description, bool allowGuests = false}) async {
    created.add(title);
    lastAllowGuests = allowGuests;
    return MeetingInfo(
      id: 'new',
      code: 'newcode1234',
      title: title.trim(),
      createdBy: 'me',
      scheduledAt: scheduledAt,
      allowGuests: allowGuests,
      guestUrl: allowGuests ? 'https://erp.svndts.com/meet/newcode1234?org=$_org' : '',
    );
  }

  @override
  Future<MeetingInfo> setGuests(String id, bool allowGuests) async {
    guestCalls.add('$id:$allowGuests');
    final m = items.firstWhere((e) => e.id == id);
    return MeetingInfo(
      id: m.id,
      code: m.code,
      title: m.title,
      createdBy: m.createdBy,
      allowGuests: allowGuests,
      guestUrl: allowGuests ? 'https://erp.svndts.com/meet/${m.code}?org=$_org' : '',
    );
  }

  @override
  Future<List<MeetingInfo>> mine() async => items;

  @override
  Future<MeetingInfo> byCode(String code) async => items.firstWhere((m) => m.code == code);

  @override
  Future<void> delete(String id) async {
    deleted.add(id);
  }
}

const _org = 'cccccccc-0000-4000-8000-000000000001';

MeetingInfo _m(String id, String title, {String by = 'me', DateTime? at}) =>
    MeetingInfo(id: id, code: 'code${id}abcdef', title: title, createdBy: by, scheduledAt: at);

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await AppI18n.instance.init();
  });

  Future<void> openMenu(WidgetTester tester, String id) async {
    await tester.ensureVisible(find.byKey(Key('meetingMenu-$id')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('meetingMenu-$id')));
    await tester.pumpAndSettle();
  }

  testWidgets('Họp trực tuyến: một màn có người tổ chức, khung đường dẫn, ô khách và bảng danh sách phòng họp', (tester) async {
    final api = _Api([_m('1', 'Họp của tôi'), _m('2', 'Họp của người khác', by: 'other')]);
    await tester.pumpWidget(
      MaterialApp(
        home: MeetingHubScreen(api: api, me: 'me', organizer: 'Nguyễn Văn A'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Họp trực tuyến'), findsOneWidget);
    expect(find.text('Người tổ chức'), findsOneWidget);
    expect(find.text('Nguyễn Văn A'), findsOneWidget);
    expect(find.text('Đường dẫn phòng họp'), findsOneWidget);
    expect(find.text('Có link sau khi tạo cuộc họp'), findsOneWidget);
    expect(find.text('Cho phép khách tham gia cuộc họp'), findsOneWidget);
    expect(find.text('Danh sách phòng họp'), findsOneWidget);
    expect(find.text('Tên phòng họp'), findsOneWidget);
    expect(find.text('Họp của tôi'), findsOneWidget);
    expect(find.text('Họp của người khác'), findsOneWidget);
    expect(find.text('https://erp.svndts.com/meet/code1abcdef'), findsOneWidget);
  });

  testWidgets('Danh sách: chỉ người tạo có Thu hồi trong menu "…"; bấm ra ngoài thì menu đóng', (tester) async {
    final api = _Api([_m('1', 'Họp của tôi'), _m('2', 'Họp của người khác', by: 'other')]);
    await tester.pumpWidget(
      MaterialApp(
        home: MeetingHubScreen(api: api, me: 'me'),
      ),
    );
    await tester.pumpAndSettle();
    await openMenu(tester, '2');
    expect(find.text('Thu hồi link'), findsNothing);
    expect(find.text('Sao chép link'), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.text('Sao chép link'), findsNothing);
    await openMenu(tester, '1');
    expect(find.text('Thu hồi link'), findsOneWidget);
  });

  testWidgets('Danh sách: thu hồi link hỏi xác nhận rồi bỏ khỏi danh sách', (tester) async {
    final api = _Api([_m('1', 'Họp của tôi')]);
    await tester.pumpWidget(
      MaterialApp(
        home: MeetingHubScreen(api: api, me: 'me'),
      ),
    );
    await tester.pumpAndSettle();
    await openMenu(tester, '1');
    await tester.tap(find.text('Thu hồi link'));
    await tester.pumpAndSettle();
    expect(find.text('Thu hồi link cuộc họp?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Thu hồi link'));
    await tester.pumpAndSettle();
    expect(api.deleted, ['1']);
    expect(find.text('Họp của tôi'), findsNothing);
    await tester.pump(const Duration(seconds: 4)); // hết thời gian hiện toast
  });

  testWidgets('Danh sách trống báo chưa có; dán link sai báo lỗi', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MeetingHubScreen(api: _Api([]), me: 'me'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Chưa có cuộc họp nào.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('meetingJoinField')), 'https://khac.example.com/meet/abc123XYZ9');
    await tester.ensureVisible(find.widgetWithText(OutlinedButton, 'Tham gia'));
    await tester.tap(find.widgetWithText(OutlinedButton, 'Tham gia'));
    await tester.pump();
    expect(find.text('Link hoặc mã cuộc họp không hợp lệ.'), findsOneWidget);
  });

  testWidgets('Tạo cuộc họp: bắt buộc tên, rồi hiện link với Sao chép / Mời / Vào họp ngay và đưa lên danh sách', (tester) async {
    final api = _Api([]);
    await tester.pumpWidget(
      MaterialApp(
        home: MeetingHubScreen(api: api, me: 'me'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('meetingSubmit')));
    await tester.pump();
    expect(find.text('Vui lòng nhập tên cuộc họp.'), findsOneWidget);
    expect(api.created, isEmpty);
    await tester.enterText(find.byKey(const Key('meetingTitle')), '  Họp giao ban  ');
    await tester.tap(find.byKey(const Key('meetingSubmit')));
    await tester.pumpAndSettle();
    expect(api.created, ['  Họp giao ban  ']);
    expect(find.text('https://erp.svndts.com/meet/newcode1234'), findsNWidgets(2)); // khung đường dẫn + dòng trong bảng
    expect(find.text('Vào họp ngay'), findsOneWidget);
    expect(find.text('Sao chép'), findsOneWidget);
    expect(find.text('Mời'), findsOneWidget);
    expect(find.byKey(const Key('meetingRow-new')), findsOneWidget);
    // Làm mới = tạo cuộc họp khác: xoá form, bỏ link.
    await tester.tap(find.byTooltip('Tạo cuộc họp khác'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('meetingSubmit')), findsOneWidget);
    expect(find.text('Có link sau khi tạo cuộc họp'), findsOneWidget);
  });

  test('liên kết /meet/<mã> đi qua DeepLinkService và bộ điều hướng thành mã cuộc họp', () {
    final path = DeepLinkService.normalizeToWebPath('https://erp.svndts.com/meet/abc123XYZ9');
    expect(path, '/meet/abc123XYZ9');
    expect(NotificationRouter.meetingCodeOf({'deepLink': path, 'webLink': path}), 'abc123XYZ9');
    expect(NotificationRouter.meetingCodeOf({'deepLink': 'savinaerp://meet/abc123XYZ9'}), 'abc123XYZ9');
    // Một mã trơn trong payload không phải link họp: không được tự mở họp.
    expect(NotificationRouter.meetingCodeOf({'deepLink': 'abc123XYZ9'}), isNull);
    expect(NotificationRouter.meetingCodeOf({'deepLink': '/chat/abc123XYZ9'}), isNull);
    expect(NotificationRouter.meetingCodeOf({}), isNull);
  });

  testWidgets('Tạo cuộc họp có "Cho phép khách tham gia": gửi cờ khách, hiện link khách và nút mời khách', (tester) async {
    final api = _Api([]);
    await tester.pumpWidget(
      MaterialApp(
        home: MeetingHubScreen(api: api, me: 'me'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('meetingTitle')), 'Họp với đối tác');
    await tester.tap(find.byKey(const Key('meetingAllowGuests')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('meetingSubmit')));
    await tester.pumpAndSettle();
    expect(api.lastAllowGuests, isTrue);
    expect(find.text('https://erp.svndts.com/meet/newcode1234?org=$_org'), findsOneWidget);
    expect(find.text('Mời khách'), findsOneWidget);
  });

  testWidgets('Tạo cuộc họp không bật khách: không có link khách', (tester) async {
    final api = _Api([]);
    await tester.pumpWidget(
      MaterialApp(
        home: MeetingHubScreen(api: api, me: 'me'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('meetingTitle')), 'Nội bộ');
    await tester.tap(find.byKey(const Key('meetingSubmit')));
    await tester.pumpAndSettle();
    expect(api.lastAllowGuests, isFalse);
    expect(find.text('Mời khách'), findsNothing);
  });

  testWidgets('Danh sách: người tạo bật cho khách trong menu thì có lời mời khách; cuộc họp của người khác không có mục này', (tester) async {
    final api = _Api([_m('1', 'Họp của tôi'), _m('2', 'Họp của người khác', by: 'other')]);
    await tester.pumpWidget(
      MaterialApp(
        home: MeetingHubScreen(api: api, me: 'me'),
      ),
    );
    await tester.pumpAndSettle();
    await openMenu(tester, '2');
    expect(find.byKey(const Key('meetingGuests-2')), findsNothing);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    await openMenu(tester, '1');
    await tester.tap(find.byKey(const Key('meetingGuests-1')));
    await tester.pumpAndSettle();
    expect(api.guestCalls, ['1:true']);
    expect(find.text('Có khách'), findsOneWidget);
    await openMenu(tester, '1');
    expect(find.text('Gửi lời mời cho khách'), findsOneWidget);
    // Chờ thông báo nhỏ ("Đã cho khách tham gia") tự tắt.
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('Họp trực tuyến không tràn (RenderFlex overflow) ở màn 320, 360, 412, 600, 900 px, trước và sau khi tạo có khách', (tester) async {
    for (final width in [320.0, 360.0, 412.0, 600.0, 900.0]) {
      tester.view.physicalSize = Size(width, 1800);
      tester.view.devicePixelRatio = 1;
      final api = _Api([_m('1', 'Họp với đối tác Posotec về tiến độ lắp đặt hệ thống', at: DateTime(2030, 1, 2, 9)), _m('2', 'Giao ban', by: 'other')]);
      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey(width),
          home: MeetingHubScreen(api: api, me: 'me', organizer: 'Nguyễn Văn A'),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'trước khi tạo, rộng $width');
      await tester.enterText(find.byKey(const Key('meetingTitle')), 'Kế hoạch năm');
      await tester.tap(find.byKey(const Key('meetingAllowGuests')));
      await tester.tap(find.byKey(const Key('meetingSubmit')));
      await tester.pumpAndSettle();
      expect(find.text('Mời khách'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'sau khi tạo, rộng $width');
    }
    addTearDown(tester.view.reset);
  });

  test('nhận diện link khách: có org là UUID, đúng miền ERP, đúng dạng /meet/<mã>', () {
    expect(isGuestMeetingLink('/meet/abc123XYZ9?org=$_org'), isTrue);
    expect(isGuestMeetingLink('https://erp.svndts.com/meet/abc123XYZ9?org=$_org'), isTrue);
    expect(isGuestMeetingLink('/meet/abc123XYZ9'), isFalse);
    expect(isGuestMeetingLink('/meet/abc123XYZ9?org=abc'), isFalse);
    expect(isGuestMeetingLink('https://evil.test/meet/abc123XYZ9?org=$_org'), isFalse);
    expect(isGuestMeetingLink('/chat/abc123XYZ9?org=$_org'), isFalse);
    final guest = MeetingInfo(id: 'm', code: 'abc123XYZ9', title: 'Họp', createdBy: 'me', guestUrl: 'https://erp.svndts.com/meet/abc123XYZ9?org=$_org');
    expect(meetingGuestShareText(guest), contains('?org=$_org'));
    expect(meetingGuestShareText(guest), contains('không cần tài khoản'));
    final parsed = MeetingInfo.tryParse({
      'id': 'm',
      'code': 'abc123XYZ9',
      'title': 'x',
      'allowGuests': true,
      'guestUrl': 'https://erp.svndts.com/meet/abc123XYZ9?org=$_org',
    });
    expect(parsed?.allowGuests, isTrue);
    expect(parsed?.guestUrl, contains('?org='));
  });

  test('app nhận link khách khi CHƯA đăng nhập: mở trình duyệt để vào như khách, không giữ chờ đăng nhập; đã đăng nhập thì vào như nhân viên', () {
    final opened = <Uri>[];
    final service = DeepLinkService.instance;
    final saved = service.openInBrowser;
    service.openInBrowser = (url) async {
      opened.add(url);
      return true;
    };
    addTearDown(() => service.openInBrowser = saved);
    service.handleIncomingLink('https://erp.svndts.com/meet/guest12345a?org=$_org', isLoggedIn: false);
    expect(opened.map((u) => u.toString()), ['https://erp.svndts.com/meet/guest12345a?org=$_org']);
    // Link thường của nhân viên khi chưa đăng nhập: không mở trình duyệt (chờ đăng nhập như cũ).
    service.handleIncomingLink('https://erp.svndts.com/meet/staff12345b', isLoggedIn: false);
    expect(opened, hasLength(1));
  });
}
