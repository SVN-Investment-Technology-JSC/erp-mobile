import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/features/call/domain/call_launch_inbox.dart';
import 'package:power_quality_analysis/features/call/domain/meeting_api.dart';
import 'package:power_quality_analysis/features/call/domain/meeting_chat_share.dart';
import 'package:power_quality_analysis/features/call/domain/meeting_logic.dart';
import 'package:power_quality_analysis/features/call/presentation/screens/meeting_hub_screen.dart';
import 'package:power_quality_analysis/features/notifications/data/models/notification_models.dart';
import 'package:power_quality_analysis/features/notifications/data/services/notification_router.dart';
import 'package:power_quality_analysis/features/calendar/domain/calendar_models.dart';
import 'package:power_quality_analysis/services/deep_link_service.dart';

class _Api implements MeetingApi {
  _Api(this.items);
  List<MeetingInfo> items;
  final deleted = <String>[];
  final created = <String>[];
  final guestCalls = <String>[];
  bool? lastAllowGuests;
  DateTime? lastScheduledAt;
  List<String>? lastParticipants;
  String? failWith;

  @override
  Future<MeetingInfo> create({
    required String title,
    DateTime? scheduledAt,
    String? description,
    bool allowGuests = false,
    List<String> participantUserIds = const [],
  }) async {
    if (failWith != null) throw MeetingApiException(failWith!);
    created.add(title);
    lastAllowGuests = allowGuests;
    lastScheduledAt = scheduledAt;
    lastParticipants = participantUserIds;
    final n = created.length;
    return MeetingInfo(
      id: 'new$n',
      code: 'newcode$n',
      title: title.trim(),
      createdBy: 'me',
      scheduledAt: scheduledAt,
      allowGuests: allowGuests,
      guestUrl: allowGuests ? 'https://erp.svndts.com/meet/newcode$n?org=$_org' : '',
      role: MeetingRole.owner,
      participants: [for (final id in participantUserIds) MeetingParticipant(userId: id, name: 'Người $id')],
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

/// Cây phòng ban của Lịch biểu (dạng phẳng như máy chủ trả).
CalendarPeopleTree _tree() => CalendarPeopleTree.fromJson({
  'units': [
    {'id': 'tc', 'name': 'Phòng Tài chính', 'parentId': null, 'sortOrder': 1},
    {'id': 'kt', 'name': 'Phòng Kỹ thuật', 'parentId': null, 'sortOrder': 2},
  ],
  'people': [
    {'userId': 'me', 'name': 'Chính Tôi', 'positionName': 'Giám đốc', 'unitId': null},
    {'userId': 'u1', 'name': 'Lê Thị Kế Toán', 'positionName': 'Kế toán trưởng', 'unitId': 'tc'},
    {'userId': 'u2', 'name': 'Phạm Văn Kỹ Sư', 'positionName': 'Kỹ sư', 'unitId': 'kt'},
  ],
});

final _owned = MeetingInfo(
  id: 'own',
  code: 'ownroom123',
  title: 'Phòng tôi tạo',
  createdBy: 'me',
  url: 'https://erp.svndts.com/meet/ownroom123',
  scheduledAt: DateTime(2030, 1, 2, 9),
  role: MeetingRole.owner,
  allowGuests: true,
  guestUrl: 'https://erp.svndts.com/meet/ownroom123?org=$_org',
  participants: const [
    MeetingParticipant(userId: 'u1', name: 'Lê Thị Kế Toán', positionName: 'Kế toán trưởng', unitName: 'Phòng Tài chính'),
    MeetingParticipant(userId: 'u2', name: 'Phạm Văn Kỹ Sư', positionName: 'Kỹ sư'),
  ],
);

final _invited = MeetingInfo(
  id: 'inv',
  code: 'invroom456',
  title: 'Phòng được mời',
  createdBy: 'other',
  creatorName: 'Trần Văn Bình',
  role: MeetingRole.invited,
  // Máy chủ không trả link khách cho người được mời; dù có cũng không hiện.
  allowGuests: true,
  guestUrl: 'https://erp.svndts.com/meet/invroom456?org=$_org',
  participants: const [MeetingParticipant(userId: 'me', name: 'Chính Tôi')],
);

/// Chat giả cho "Chia sẻ vào chat": hai nhóm + chat 1-1 với Kế toán; [fail] chọn nơi gửi lỗi.
class _Chat implements MeetingChatGateway {
  final sent = <(String, String)>[];
  final directs = <String>[];
  bool Function(String id) fail = (_) => false;

  @override
  Future<List<MeetingChatConversation>> conversations() async => const [
    MeetingChatConversation(id: 'g-hc', kind: 'group', title: 'Nhóm Hành chính', memberCount: 12),
    MeetingChatConversation(id: 'g-kt', kind: 'group', title: 'Nhóm Kỹ thuật', memberCount: 8),
    MeetingChatConversation(id: 'd-u1', kind: 'direct', peerUserId: 'u1', memberCount: 2),
  ];

  @override
  Future<String> openDirect(String userId) async {
    directs.add(userId);
    return 'd-$userId';
  }

  @override
  Future<void> send(String conversationId, String body) async {
    if (fail(conversationId)) throw const MeetingShareException('Bạn không còn trong nhóm này.');
    sent.add((conversationId, body));
  }
}

MeetingInfo _m(String id, String title, {String by = 'me', DateTime? at}) =>
    MeetingInfo(id: id, code: 'code${id}abcdef', title: title, createdBy: by, scheduledAt: at);

/// Mở bảng chọn, tìm từng tên rồi tích, bấm Xong.
Future<void> pickPeople(WidgetTester tester, List<String> names) async {
  await tester.ensureVisible(find.byKey(const Key('meetingParticipants')));
  await tester.tap(find.byKey(const Key('meetingParticipants')));
  await tester.pumpAndSettle();
  for (final name in names) {
    await tester.enterText(find.byKey(const Key('meetingPeopleSearch')), name);
    await tester.pump();
    // Dòng người trong danh sách (không phải chữ đang gõ trong ô tìm).
    await tester.tap(find.descendant(of: find.byType(ListView), matching: find.textContaining(name)).last);
    await tester.pump();
  }
  await tester.tap(find.byKey(const Key('meetingPeopleDone')));
  await tester.pumpAndSettle();
}

/// Màn cao để cả form lẫn danh sách nằm trong khung nhìn (ListView chỉ dựng phần thấy được).
void _tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await AppI18n.instance.init();
  });

  Future<void> openMenu(WidgetTester tester, String id) async {
    // Màn thấp: thẻ phòng chưa được dựng (ListView dựng lười) thì cuộn tới.
    if (find.byKey(Key('meetingMenu-$id')).evaluate().isEmpty) {
      await tester.scrollUntilVisible(find.byKey(Key('meetingMenu-$id')), 300, scrollable: find.byType(Scrollable).first);
    }
    await tester.ensureVisible(find.byKey(Key('meetingMenu-$id')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('meetingMenu-$id')));
    await tester.pumpAndSettle();
  }

  testWidgets('Họp trực tuyến: một màn có người tổ chức, khung đường dẫn, ô khách và bảng danh sách phòng họp', (tester) async {
    _tall(tester);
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

  testWidgets('Tạo cuộc họp: bắt buộc tên; tạo xong form trống ngay, link tự sao chép, phòng mới lên đầu danh sách và được tô sáng', (tester) async {
    final clip = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') clip.add((call.arguments as Map)['text'] as String);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    final api = _Api([_m('1', 'Họp cũ')]);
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
    await tester.tap(find.byKey(const Key('meetingAllowGuests')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('meetingSubmit')));
    await tester.pumpAndSettle();
    expect(api.created, ['  Họp giao ban  ']);
    expect(api.lastAllowGuests, isTrue);
    // Form trống ngay, ô khách về mặc định, khung link về trạng thái mờ + nút Tạo.
    expect(tester.widget<TextField>(find.byKey(const Key('meetingTitle'))).controller!.text, '');
    expect(tester.widget<Checkbox>(find.byKey(const Key('meetingAllowGuests'))).value, isFalse);
    expect(find.text('Có link sau khi tạo cuộc họp'), findsOneWidget);
    expect(find.byKey(const Key('meetingSubmit')), findsOneWidget);
    expect(find.text('Vào họp ngay'), findsNothing);
    // Link tự sao chép + thông báo.
    expect(clip, ['https://erp.svndts.com/meet/newcode1']);
    expect(find.text('Đã tạo cuộc họp và sao chép link.'), findsOneWidget);
    // Phòng mới nằm trên phòng cũ và được tô sáng.
    final newRow = tester.getTopLeft(find.byKey(const Key('meetingRow-new1')));
    final oldRow = tester.getTopLeft(find.byKey(const Key('meetingRow-1')));
    expect(newRow.dy, lessThan(oldRow.dy));
    Color? rowColor(String id) => (tester.widget<Container>(find.byKey(Key('meetingRow-$id'))).decoration as BoxDecoration?)?.color;
    expect(rowColor('new1'), isNot(Colors.white));
    expect(rowColor('1'), Colors.white);
    await tester.pump(const Duration(seconds: 4)); // hết thời gian hiện toast
  });

  testWidgets('Tạo hai phòng liên tiếp không cần bấm làm mới; dòng sáng chuyển sang phòng mới nhất', (tester) async {
    final api = _Api([]);
    await tester.pumpWidget(
      MaterialApp(
        home: MeetingHubScreen(api: api, me: 'me'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('meetingTitle')), 'Phòng A');
    await tester.tap(find.byKey(const Key('meetingSubmit')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('meetingTitle')), 'Phòng B');
    await tester.tap(find.byKey(const Key('meetingSubmit')));
    await tester.pumpAndSettle();
    expect(api.created, ['Phòng A', 'Phòng B']);
    expect(tester.getTopLeft(find.text('Phòng B')).dy, lessThan(tester.getTopLeft(find.text('Phòng A')).dy));
    Color? rowColor(String id) => (tester.widget<Container>(find.byKey(Key('meetingRow-$id'))).decoration as BoxDecoration?)?.color;
    expect(rowColor('new2'), isNot(Colors.white));
    expect(rowColor('new1'), Colors.white);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('Tạo lỗi: báo lỗi, giữ nguyên dữ liệu form để sửa', (tester) async {
    final api = _Api([])..failWith = 'Bạn tạo quá nhiều cuộc họp.';
    await tester.pumpWidget(
      MaterialApp(
        home: MeetingHubScreen(api: api, me: 'me'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('meetingTitle')), 'Giao ban');
    await tester.tap(find.byKey(const Key('meetingAllowGuests')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('meetingSubmit')));
    await tester.pumpAndSettle();
    expect(find.text('Bạn tạo quá nhiều cuộc họp.'), findsOneWidget);
    expect(tester.widget<TextField>(find.byKey(const Key('meetingTitle'))).controller!.text, 'Giao ban');
    expect(tester.widget<Checkbox>(find.byKey(const Key('meetingAllowGuests'))).value, isTrue);
    expect(find.text('Chưa có cuộc họp nào.'), findsOneWidget);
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

  testWidgets('Tạo cuộc họp có "Cho phép khách tham gia": gửi cờ khách; phòng mới có nhãn "Có khách" và menu có lời mời khách', (tester) async {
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
    expect(find.text('Có khách'), findsOneWidget);
    await openMenu(tester, 'new1');
    expect(find.text('Gửi lời mời cho khách'), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('Tạo cuộc họp không bật khách: không gửi cờ khách, không có nhãn khách', (tester) async {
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
    expect(find.text('Có khách'), findsNothing);
    await tester.pump(const Duration(seconds: 4));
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
      final api = _Api([
        _m('1', 'Họp với đối tác Posotec về tiến độ lắp đặt hệ thống', at: DateTime(2030, 1, 2, 9)),
        _m('2', 'Giao ban', by: 'other'),
        _owned,
        _invited,
      ]);
      final picks = [DateTime(2030, 1, 2, 9)];
      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey(width),
          home: MeetingHubScreen(
            api: api,
            me: 'me',
            organizer: 'Nguyễn Văn A',
            loadPeopleTree: () async => _tree(),
            pickDateTime: (_, _) async => picks.removeAt(0),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'trước khi tạo, rộng $width');
      await tester.enterText(find.byKey(const Key('meetingTitle')), 'Kế hoạch năm');
      await tester.tap(find.byKey(const Key('meetingTime')));
      await tester.pumpAndSettle();
      await pickPeople(tester, ['Lê Thị Kế Toán', 'Phạm Văn Kỹ Sư']);
      expect(tester.takeException(), isNull, reason: 'đã chọn người và giờ, rộng $width');
      await tester.ensureVisible(find.byKey(const Key('meetingAllowGuests')));
      await tester.tap(find.byKey(const Key('meetingAllowGuests')));
      await tester.ensureVisible(find.byKey(const Key('meetingSubmit')));
      await tester.tap(find.byKey(const Key('meetingSubmit')));
      await tester.pumpAndSettle();
      expect(api.lastParticipants, ['u1', 'u2']);
      expect(find.byKey(const Key('meetingGuestLink-new1')), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'sau khi tạo, rộng $width');
      // Nút sao chép cạnh link và nút "…" đủ vùng chạm.
      for (final key in ['meetingCopyLink-new1', 'meetingCopyGuest-new1', 'meetingMenu-new1', 'meetingParticipants', 'meetingMembers']) {
        final size = tester.getSize(find.byKey(Key(key)));
        expect(size.height, greaterThanOrEqualTo(44), reason: '$key cao ${size.height}, rộng $width');
      }
      await tester.pump(const Duration(seconds: 4));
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

  // ------------------------------------------------------------ người tham gia, giờ bắt đầu, danh sách phòng được mời, chia sẻ vào chat

  testWidgets('Người tham gia: chọn từng người, chip hiện tên + chức danh/phòng ban, bỏ được, không gửi chính mình, tạo xong thì xoá', (tester) async {
    _tall(tester);
    final api = _Api([]);
    await tester.pumpWidget(
      MaterialApp(
        home: MeetingHubScreen(api: api, me: 'me', organizer: 'Tôi', loadPeopleTree: () async => _tree()),
      ),
    );
    await tester.pumpAndSettle();
    // Hàng mời trong khung đường dẫn; chức danh/phòng ban của NGƯỜI TỔ CHỨC (chính mình) hiện dưới người tổ chức.
    expect(find.text('Chưa mời ai'), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('meetingOrganizerRole')), matching: find.text('Giám đốc')), findsOneWidget);
    await tester.tap(find.byKey(const Key('meetingParticipants')));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(BottomSheet), matching: find.text('Phòng Tài chính (1)')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('meetingPeopleSearch')), 'chinh toi');
    await tester.pump();
    // Chính mình có trong danh bạ (đánh dấu "bạn") nhưng không bao giờ được gửi đi.
    expect(find.descendant(of: find.byType(BottomSheet), matching: find.text('Chính Tôi (bạn)')), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    await pickPeople(tester, ['Lê Thị Kế Toán', 'Phạm Văn Kỹ Sư', 'Chính Tôi']);
    expect(find.byKey(const Key('meetingChip-p:u1')), findsOneWidget);
    expect(find.byKey(const Key('meetingChip-p:u2')), findsOneWidget);
    expect(find.byKey(const Key('meetingChip-p:me')), findsNothing);
    expect(find.text('Kế toán trưởng · Phòng Tài chính'), findsOneWidget);
    expect(find.text('Kỹ sư · Phòng Kỹ thuật'), findsOneWidget);
    expect(find.text('2 thành viên'), findsOneWidget);
    // Bỏ một người.
    await tester.tap(find.byKey(const Key('meetingChipRemove-p:u2')));
    await tester.pump();
    expect(find.byKey(const Key('meetingChip-p:u2')), findsNothing);
    await tester.enterText(find.byKey(const Key('meetingTitle')), 'Họp kế toán');
    await tester.tap(find.byKey(const Key('meetingSubmit')));
    await tester.pumpAndSettle();
    expect(api.lastParticipants, ['u1']);
    // Tạo xong: danh sách chọn xoá cùng form; phòng mới hiện người tham gia.
    expect(find.byKey(const Key('meetingChip-p:u1')), findsNothing);
    expect(find.text('Chưa mời ai'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('meetingMembers-new1'))).data, '1 thành viên');
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('Không chọn ai thì không gửi người tham gia; danh bạ lỗi thì báo, không mở bảng chọn', (tester) async {
    final api = _Api([]);
    await tester.pumpWidget(
      MaterialApp(
        home: MeetingHubScreen(api: api, me: 'me', loadPeopleTree: () async => throw Exception('mạng')),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('meetingParticipants')));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('Không tải được danh sách nhân viên, vui lòng thử lại.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('meetingTitle')), 'Nội bộ');
    await tester.tap(find.byKey(const Key('meetingSubmit')));
    await tester.pumpAndSettle();
    expect(api.lastParticipants, isEmpty);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('Chỉ giờ BẮT ĐẦU: không có ô giờ kết thúc; tạo gửi giờ bắt đầu; thẻ phòng mới hiện giờ bắt đầu', (tester) async {
    final picks = <DateTime>[DateTime(2030, 1, 2, 9)];
    final api = _Api([]);
    await tester.pumpWidget(
      MaterialApp(
        home: MeetingHubScreen(api: api, me: 'me', pickDateTime: (_, _) async => picks.removeAt(0)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('meetingEndTime')), findsNothing);
    expect(find.text('Tên cuộc họp và thời gian bắt đầu'), findsOneWidget);
    await tester.tap(find.byKey(const Key('meetingTime')));
    await tester.pumpAndSettle();
    expect(find.text('09:00 02/01/2030'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('meetingTitle')), 'Giao ban');
    await tester.tap(find.byKey(const Key('meetingSubmit')));
    await tester.pumpAndSettle();
    expect(api.created, ['Giao ban']);
    expect(api.lastScheduledAt, DateTime(2030, 1, 2, 9));
    expect(tester.widget<Text>(find.byKey(const Key('meetingTimeText-new1'))).data, '09:00 02/01/2030');
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('Danh sách: phòng mình tạo + phòng được mời; link và link khách đầy đủ; người được mời không có khách/thu hồi', (tester) async {
    final api = _Api([_owned, _invited]);
    await tester.pumpWidget(
      MaterialApp(
        home: MeetingHubScreen(api: api, me: 'me'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Chủ phòng'), findsOneWidget);
    expect(find.text('Được mời bởi Trần Văn Bình'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('meetingTimeText-own'))).data, '09:00 02/01/2030');
    expect(tester.widget<Text>(find.byKey(const Key('meetingMembers-own'))).data, '2 thành viên');
    expect(tester.widget<Text>(find.byKey(const Key('meetingMembers-inv'))).data, '1 thành viên');
    // Link của tôi: đủ, không rút gọn.
    for (final id in ['own', 'inv']) {
      final link = tester.widget<Text>(find.byKey(Key('meetingLinkText-$id')));
      expect(link.data, startsWith('https://erp.svndts.com/meet/'));
      expect(link.maxLines, isNull);
      expect(link.overflow, isNull);
    }
    // Link khách chỉ ở phòng mình tạo đang bật khách.
    expect(tester.widget<Text>(find.byKey(const Key('meetingGuestLink-own'))).data, 'https://erp.svndts.com/meet/ownroom123?org=$_org');
    expect(find.byKey(const Key('meetingGuestLink-inv')), findsNothing);
    // Người tham gia không nằm trên thẻ mà ở "Xem chi tiết": tên + chức danh · phòng ban, hiện hết.
    expect(find.text('Lê Thị Kế Toán'), findsNothing);
    await openMenu(tester, 'own');
    await tester.tap(find.text('Xem chi tiết'));
    await tester.pumpAndSettle();
    final details = find.byKey(const Key('meetingDetails'));
    expect(find.descendant(of: details, matching: find.text('Lê Thị Kế Toán')), findsOneWidget);
    expect(find.descendant(of: details, matching: find.text('Kế toán trưởng · Phòng Tài chính')), findsOneWidget);
    expect(find.descendant(of: details, matching: find.text('Kỹ sư')), findsOneWidget);
    expect(find.descendant(of: details, matching: find.text('Người tham gia (2)')), findsOneWidget);
    expect(find.descendant(of: details, matching: find.text('https://erp.svndts.com/meet/ownroom123?org=$_org')), findsOneWidget);
    await tester.tap(find.byKey(const Key('meetingDetailsClose')));
    await tester.pumpAndSettle();
    // Menu của phòng được mời: Xem chi tiết, Vào họp, Sao chép, Chia sẻ vào chat.
    await openMenu(tester, 'inv');
    expect(find.text('Xem chi tiết'), findsOneWidget);
    expect(find.text('Vào họp'), findsOneWidget);
    expect(find.text('Sao chép link'), findsOneWidget);
    expect(find.text('Chia sẻ vào chat'), findsOneWidget);
    expect(find.text('Thu hồi link'), findsNothing);
    expect(find.byKey(const Key('meetingGuests-inv')), findsNothing);
    expect(find.text('Gửi lời mời cho khách'), findsNothing);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    await openMenu(tester, 'own');
    expect(find.text('Thu hồi link'), findsOneWidget);
    expect(find.byKey(const Key('meetingGuests-own')), findsOneWidget);
    expect(find.text('Gửi lời mời cho khách'), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
  });

  testWidgets(
    'Chia sẻ vào chat: nhiều nhóm + người chưa có hội thoại (mở 1-1), ghi chú, link khách chỉ khi chủ phòng tích; lỗi một nơi thì thử lại riêng nơi đó',
    (tester) async {
      _tall(tester);
      final chat = _Chat()..fail = (id) => id == 'g-kt';
      await tester.pumpWidget(
        MaterialApp(
          home: MeetingHubScreen(api: _Api([_owned, _invited]), me: 'me', loadPeopleTree: () async => _tree(), chatGateway: chat),
        ),
      );
      await tester.pumpAndSettle();
      await openMenu(tester, 'own');
      await tester.tap(find.text('Chia sẻ vào chat'));
      await tester.pumpAndSettle();
      // Chat 1-1 sẵn có hiện tên người (từ danh bạ).
      expect(find.byKey(const Key('meetingShareOption-c:d-u1')), findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('meetingShareOption-c:d-u1')), matching: find.text('Lê Thị Kế Toán')), findsOneWidget);
      await tester.tap(find.byKey(const Key('meetingShareOption-c:g-hc')));
      await tester.tap(find.byKey(const Key('meetingShareOption-c:g-kt')));
      await tester.pump();
      await tester.enterText(find.byKey(const Key('meetingShareSearch')), 'pham van');
      await tester.pump();
      await tester.tap(find.byKey(const Key('meetingShareOption-u:u2')));
      await tester.enterText(find.byKey(const Key('meetingShareNote')), 'Nhớ mang số liệu');
      await tester.pump();
      final guest = find.byKey(const Key('meetingShareGuest'));
      expect(tester.widget<CheckboxListTile>(guest).value, isFalse, reason: 'mặc định không kèm link khách');
      await tester.tap(guest);
      await tester.pump();
      expect(find.text('Đã chọn 3 nơi nhận'), findsOneWidget);
      await tester.tap(find.byKey(const Key('meetingShareSend')));
      await tester.pumpAndSettle();
      expect(chat.directs, ['u2']);
      expect(chat.sent.map((e) => e.$1), ['g-hc', 'd-u2']);
      final body = chat.sent.first.$2;
      expect(body, startsWith('Nhớ mang số liệu\n\nMời bạn tham gia cuộc họp "Phòng tôi tạo" (09:00 02/01/2030):'));
      expect(body, contains('https://erp.svndts.com/meet/ownroom123'));
      expect(body, contains('?org=$_org'));
      // Nơi lỗi: lý do + Thử lại; bảng vẫn mở.
      expect(find.text('Lỗi: Bạn không còn trong nhóm này.'), findsOneWidget);
      expect(find.text('Gửi lại nơi lỗi (1)'), findsOneWidget);
      chat.fail = (_) => false;
      await tester.tap(find.byKey(const Key('meetingShareRetry-c:g-kt')));
      await tester.pumpAndSettle();
      expect(chat.sent.map((e) => e.$1), ['g-hc', 'd-u2', 'g-kt'], reason: 'thử lại chỉ gửi nơi lỗi');
      expect(find.byKey(const Key('meetingShareSend')), findsNothing, reason: 'gửi đủ thì đóng');
      expect(find.text('Đã chia sẻ vào 3 cuộc trò chuyện.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      // Người được mời: không có "Kèm link cho khách", tin không có link khách.
      await openMenu(tester, 'inv');
      await tester.tap(find.text('Chia sẻ vào chat'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('meetingShareGuest')), findsNothing);
      await tester.tap(find.byKey(const Key('meetingShareOption-c:g-hc')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('meetingShareSend')));
      await tester.pumpAndSettle();
      expect(chat.sent.last.$2, isNot(contains('?org=')));
      await tester.pump(const Duration(seconds: 4));
    },
  );

  for (final width in [320.0, 360.0, 412.0]) {
    testWidgets('Bảng chia sẻ ở $width px, bàn phím mở: không tràn, nút Gửi luôn thấy, vùng chạm ≥ 44', (tester) async {
      tester.view.physicalSize = Size(width, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: MeetingHubScreen(api: _Api([_owned]), me: 'me', loadPeopleTree: () async => _tree(), chatGateway: _Chat()),
        ),
      );
      await tester.pumpAndSettle();
      await openMenu(tester, 'own');
      await tester.tap(find.text('Chia sẻ vào chat'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('meetingShareOption-c:g-hc')));
      await tester.tap(find.byKey(const Key('meetingShareOption-c:g-kt')));
      await tester.pump();
      expect(tester.getSize(find.byKey(const Key('meetingShareRemove-c:g-hc'))).height, greaterThanOrEqualTo(44));
      await tester.enterText(find.byKey(const Key('meetingShareNote')), 'Ghi chú khá dài để xem có tràn không khi màn hẹp và bàn phím đang mở');
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'rộng $width');
      final send = tester.getRect(find.byKey(const Key('meetingShareSend')));
      expect(send.bottom, lessThanOrEqualTo(640 - 300 + 0.5));
      expect(send.height, greaterThanOrEqualTo(44));
    });
  }

  testWidgets('Bấm thông báo mời họp (chat/meeting, deepLink /meet/<mã>) ở chuông hoặc push: mở đúng phòng họp', (tester) async {
    final opened = <String>[];
    CallLaunchInbox.listenMeeting(opened.add);
    addTearDown(() => CallLaunchInbox.listenMeeting(null));
    late BuildContext ctx;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) {
            ctx = c;
            return const SizedBox();
          },
        ),
      ),
    );
    // Gói push FCM của thông báo (notification-worker): module chat, category meeting, deepLink + webLink.
    await NotificationRouter.navigateFromPayload(ctx, {
      'type': 'notification.created',
      'notificationId': 'n1',
      'module': 'chat',
      'category': 'meeting',
      'sourceType': 'meeting',
      'targetId': 'm1',
      'deepLink': '/meet/abc123XYZ9',
      'webLink': '/meet/abc123XYZ9',
    });
    expect(opened, ['abc123XYZ9']);
    // Bấm trong chuông thông báo của app.
    final record = NotificationRecord.fromJson({
      'id': 'n2',
      'module': 'chat',
      'category': 'meeting',
      'title': 'Nguyễn Văn A mời bạn họp trực tuyến',
      'body': 'Giao ban · 09:00 02/01/2030',
      'deepLink': '/meet/xyz789ABC1',
      'sourceType': 'meeting',
      'sourceId': 'm2',
      'createdAt': '2030-01-01T00:00:00Z',
    });
    expect(record.categoryVietnamese, 'Mời họp trực tuyến');
    await NotificationRouter.navigateFromRecord(ctx, record);
    expect(opened, ['abc123XYZ9', 'xyz789ABC1']);
  });
}
