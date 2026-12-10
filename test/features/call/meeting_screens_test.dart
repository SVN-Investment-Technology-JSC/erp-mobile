import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/features/call/domain/meeting_api.dart';
import 'package:power_quality_analysis/features/call/domain/meeting_logic.dart';
import 'package:power_quality_analysis/features/call/presentation/screens/meeting_create_screen.dart';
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

  testWidgets('Họp: liệt kê cuộc họp của tôi, người tạo có nút thu hồi, người khác thì không', (tester) async {
    final api = _Api([_m('1', 'Họp của tôi'), _m('2', 'Họp của người khác', by: 'other')]);
    await tester.pumpWidget(MaterialApp(home: MeetingHubScreen(api: api, me: 'me')));
    await tester.pumpAndSettle();
    expect(find.text('Cuộc họp của tôi'), findsWidgets);
    expect(find.text('Họp của tôi'), findsOneWidget);
    expect(find.text('Họp của người khác'), findsOneWidget);
    expect(find.byIcon(Icons.link_off_rounded), findsOneWidget);
    expect(find.text('https://erp.svndts.com/meet/code1abcdef'), findsOneWidget);
  });

  testWidgets('Họp: thu hồi link hỏi xác nhận rồi bỏ khỏi danh sách', (tester) async {
    final api = _Api([_m('1', 'Họp của tôi')]);
    await tester.pumpWidget(MaterialApp(home: MeetingHubScreen(api: api, me: 'me')));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.link_off_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Thu hồi link cuộc họp?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Thu hồi link'));
    await tester.pumpAndSettle();
    expect(api.deleted, ['1']);
    expect(find.text('Họp của tôi'), findsNothing);
    await tester.pump(const Duration(seconds: 4)); // hết thời gian hiện toast
  });

  testWidgets('Họp: danh sách trống có hướng dẫn; dán link sai báo lỗi', (tester) async {
    await tester.pumpWidget(MaterialApp(home: MeetingHubScreen(api: _Api([]), me: 'me')));
    await tester.pumpAndSettle();
    expect(find.textContaining('chưa có cuộc họp nào'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'https://khac.example.com/meet/abc123XYZ9');
    await tester.tap(find.widgetWithText(FilledButton, 'Tham gia'));
    await tester.pump();
    expect(find.text('Link hoặc mã cuộc họp không hợp lệ.'), findsOneWidget);
  });

  testWidgets('Tạo cuộc họp: bắt buộc tên, rồi hiện link để sao chép/chia sẻ', (tester) async {
    final api = _Api([]);
    await tester.pumpWidget(MaterialApp(home: MeetingCreateScreen(api: api)));
    await tester.tap(find.widgetWithText(FilledButton, 'Tạo cuộc họp'));
    await tester.pump();
    expect(find.text('Vui lòng nhập tên cuộc họp.'), findsOneWidget);
    expect(api.created, isEmpty);
    await tester.enterText(find.byType(TextField).first, '  Họp giao ban  ');
    await tester.tap(find.widgetWithText(FilledButton, 'Tạo cuộc họp'));
    await tester.pumpAndSettle();
    expect(api.created, ['  Họp giao ban  ']);
    expect(find.text('Đã tạo cuộc họp'), findsOneWidget);
    expect(find.text('https://erp.svndts.com/meet/newcode1234'), findsOneWidget);
    expect(find.text('Vào họp ngay'), findsOneWidget);
    expect(find.text('Sao chép link'), findsOneWidget);
    expect(find.text('Chia sẻ link'), findsOneWidget);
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

  testWidgets('Tạo cuộc họp có "Cho khách tham gia": gửi cờ khách, hiện link khách và nút gửi lời mời cho khách', (tester) async {
    final api = _Api([]);
    await tester.pumpWidget(MaterialApp(home: MeetingCreateScreen(api: api)));
    await tester.enterText(find.byType(TextField).first, 'Họp với đối tác');
    await tester.tap(find.byKey(const Key('meetingAllowGuests')));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Tạo cuộc họp'));
    await tester.pumpAndSettle();
    expect(api.lastAllowGuests, isTrue);
    expect(find.text('https://erp.svndts.com/meet/newcode1234?org=$_org'), findsOneWidget);
    expect(find.text('Gửi lời mời cho khách'), findsOneWidget);
  });

  testWidgets('Tạo cuộc họp không bật khách: không có link khách', (tester) async {
    final api = _Api([]);
    await tester.pumpWidget(MaterialApp(home: MeetingCreateScreen(api: api)));
    await tester.enterText(find.byType(TextField).first, 'Nội bộ');
    await tester.tap(find.widgetWithText(FilledButton, 'Tạo cuộc họp'));
    await tester.pumpAndSettle();
    expect(api.lastAllowGuests, isFalse);
    expect(find.text('Gửi lời mời cho khách'), findsNothing);
  });

  testWidgets('Cuộc họp của tôi: người tạo bật cho khách thì hiện link khách; cuộc họp của người khác không có công tắc', (tester) async {
    final api = _Api([_m('1', 'Họp của tôi'), _m('2', 'Họp của người khác', by: 'other')]);
    await tester.pumpWidget(MaterialApp(home: MeetingHubScreen(api: api, me: 'me')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('meetingGuests-1')), findsOneWidget);
    expect(find.byKey(const Key('meetingGuests-2')), findsNothing);
    await tester.tap(find.byKey(const Key('meetingGuests-1')));
    await tester.pumpAndSettle();
    expect(api.guestCalls, ['1:true']);
    expect(find.text('https://erp.svndts.com/meet/code1abcdef?org=$_org'), findsOneWidget);
    // Chờ thông báo nhỏ ("Đã cho khách tham gia") tự tắt.
    await tester.pump(const Duration(seconds: 5));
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
    final parsed = MeetingInfo.tryParse({'id': 'm', 'code': 'abc123XYZ9', 'title': 'x', 'allowGuests': true, 'guestUrl': 'https://erp.svndts.com/meet/abc123XYZ9?org=$_org'});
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
