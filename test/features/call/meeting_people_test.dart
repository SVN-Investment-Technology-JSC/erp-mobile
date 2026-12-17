import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/features/calendar/domain/calendar_models.dart';
import 'package:power_quality_analysis/features/call/domain/meeting_api.dart';
import 'package:power_quality_analysis/features/call/domain/meeting_logic.dart';
import 'package:power_quality_analysis/features/call/domain/meeting_people.dart';
import 'package:power_quality_analysis/features/call/presentation/screens/meeting_hub_screen.dart';
import 'package:power_quality_analysis/features/call/presentation/widgets/meeting_people_sheet.dart';

class _Api implements MeetingApi {
  final created = <String>[];
  List<String>? lastParticipants;

  @override
  Future<MeetingInfo> create({
    required String title,
    DateTime? scheduledAt,
    String? description,
    bool allowGuests = false,
    List<String> participantUserIds = const [],
  }) async {
    created.add(title);
    lastParticipants = participantUserIds;
    return MeetingInfo(id: 'new${created.length}', code: 'newcode${created.length}', title: title, createdBy: 'me', role: MeetingRole.owner);
  }

  @override
  Future<MeetingInfo> setGuests(String id, bool allowGuests) => throw UnimplementedError();

  @override
  Future<List<MeetingInfo>> mine() async => const [];

  @override
  Future<MeetingInfo> byCode(String code) => throw UnimplementedError();

  @override
  Future<void> delete(String id) async {}
}

/// Sơ đồ tổ chức nhỏ (dạng phẳng như máy chủ trả): "me" thuộc 2 phòng, a4 thuộc 2 phòng, u0 không thuộc phòng nào.
CalendarPeopleTree _org() => CalendarPeopleTree.fromJson({
  'units': [
    {'id': 'd', 'name': 'Ban Giám đốc', 'parentId': null, 'sortOrder': 1},
    {'id': 'k', 'name': 'Phòng Kỹ thuật', 'parentId': null, 'sortOrder': 2},
    {'id': 'k1', 'name': 'Tổ Lắp đặt', 'parentId': 'k', 'sortOrder': 1},
    {'id': 'k2', 'name': 'Tổ Bảo trì', 'parentId': 'k', 'sortOrder': 2},
    {'id': 't', 'name': 'Phòng Tài chính', 'parentId': null, 'sortOrder': 3},
  ],
  'people': [
    {'userId': 'me', 'name': 'An Chủ Phòng', 'positionName': 'Giám đốc', 'unitId': 'd'},
    {'userId': 'me', 'name': 'An Chủ Phòng', 'positionName': 'Giám đốc', 'unitId': 'k'},
    {'userId': 'a1', 'name': 'Bình Kỹ Sư', 'positionName': 'Kỹ sư', 'unitId': 'k'},
    {'userId': 'a2', 'name': 'Cường Kỹ Sư', 'positionName': 'Kỹ sư', 'unitId': 'k1'},
    {'userId': 'a3', 'name': 'Dũng Công Nhân', 'positionName': 'Công nhân', 'unitId': 'k1'},
    {'userId': 'a4', 'name': 'Em Công Nhân', 'positionName': 'Công nhân', 'unitId': 'k2'},
    {'userId': 'a4', 'name': 'Em Công Nhân', 'positionName': 'Công nhân', 'unitId': 't'},
    {'userId': 't1', 'name': 'Giang Kế Toán', 'positionName': 'Kế toán', 'unitId': 't'},
    {'userId': 't2', 'name': 'Hà Kế Toán', 'positionName': 'Kế toán', 'unitId': 't'},
    {'userId': 't3', 'name': 'Khánh Thủ Quỹ', 'positionName': 'Thủ quỹ', 'unitId': 't'},
    {'userId': 'u0', 'name': 'Long Bảo Vệ', 'positionName': 'Bảo vệ', 'unitId': null},
  ],
});

/// Sơ đồ lớn: cây 8 tầng tên rất dài, [count] người tên/chức danh rất dài rải đều các tầng.
CalendarPeopleTree _bigOrg({int count = 260}) => CalendarPeopleTree.fromJson({
  'units': [
    for (var i = 0; i < 8; i++)
      {
        'id': 'L$i',
        'name': 'Ban quản lý dự án đầu tư xây dựng công trình giao thông và hạ tầng kỹ thuật khu vực phía Bắc cấp $i',
        'parentId': i == 0 ? null : 'L${i - 1}',
        'sortOrder': i,
      },
  ],
  'people': [
    {'userId': 'me', 'name': 'An Chủ Phòng', 'positionName': 'Giám đốc', 'unitId': 'L0'},
    for (var i = 0; i < count; i++)
      {
        'userId': 'p$i',
        'name': 'Nguyễn Thị Phương Thảo Hoàng Long Trường Giang Số $i',
        'positionName': 'Phó trưởng phòng phụ trách kỹ thuật an toàn lao động và bảo vệ môi trường nhóm ${i % 5}',
        'unitId': 'L${i % 8}',
      },
  ],
});

Future<void> _pumpHub(WidgetTester tester, _Api api, CalendarPeopleTree tree) async {
  await tester.pumpWidget(
    MaterialApp(
      home: MeetingHubScreen(api: api, me: 'me', organizer: 'An Chủ Phòng', loadPeopleTree: () async => tree),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openPicker(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const Key('meetingParticipants')));
  await tester.tap(find.byKey(const Key('meetingParticipants')));
  await tester.pumpAndSettle();
}

Future<void> _tapKey(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

String _sheetCount(WidgetTester tester) => tester.widget<Text>(find.byKey(const Key('meetingPeopleCount'))).data!;

void _view(WidgetTester tester, double width, double height) {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await AppI18n.instance.init();
  });

  group('danh bạ + gom nhóm (logic)', () {
    final dir = MeetingPeopleDirectory.fromTree(_org());

    test('phòng ban mở rộng kèm phòng con; người nhiều phòng gộp một; chức danh lấy từ positionName', () {
      expect(dir.membersOfUnit('k'), {'me', 'a1', 'a2', 'a3', 'a4'});
      expect(dir.membersOfUnit('k1'), {'a2', 'a3'});
      expect(dir.membersOfUnit('t'), {'a4', 't1', 't2', 't3'});
      expect(dir.people.length, 9);
      expect(dir.holdersOf('Kế toán'), {'t1', 't2'});
      expect(dir.holdersOf('Công nhân'), {'a3', 'a4'});
      expect(dir.unassignedIds, ['u0']);
      expect(dir.detailOf('t1'), 'Kế toán · Phòng Tài chính');
    });

    test('danh sách mời: bỏ trùng, bỏ chính mình', () {
      final selected = {...dir.membersOfUnit('k'), ...dir.membersOfUnit('t')};
      expect(selected.length, 8);
      final invitees = meetingInvitees(dir, selected, 'me');
      expect(invitees.length, 7);
      expect(invitees, isNot(contains('me')));
      expect(invitees.where((e) => e == 'a4'), hasLength(1));
    });

    test('gom chip: phòng chọn đủ → chip phòng (cao nhất), chức danh chọn đủ → chip chức danh, còn lại theo phòng hoặc từng người', () {
      List<String> labels(Set<String> ids) => groupMeetingInvitees(dir, meetingInvitees(dir, ids, 'me'), 'me').map((g) => g.label).toList();
      expect(labels({...dir.membersOfUnit('k'), ...dir.membersOfUnit('t')}), ['Phòng Kỹ thuật · 4 người', 'Kế toán · 2 người', 'Khánh Thủ Quỹ']);
      expect(labels({'a2', 'a3'}), ['Tổ Lắp đặt · 2 người']);
      expect(labels({'a1', 'a2'}), ['Kỹ sư · 2 người']);
      expect(labels({'t1', 't3'}), ['Phòng Tài chính · 2 người']);
      expect(labels({'t1', 'u0'}), ['Giang Kế Toán', 'Long Bảo Vệ']);
    });

    test('vượt 200 người thì báo rõ số cần bớt', () {
      expect(meetingInviteeLimitError(200), isNull);
      expect(meetingInviteeLimitError(203), contains('bớt 3 người'));
    });
  });

  group('chọn hàng loạt trên màn họp', () {
    testWidgets('bố cục theo mẫu: chức danh/phòng ban của NGƯỜI TỔ CHỨC dưới người tổ chức; hàng "N thành viên" + Mời nằm trong khung đường dẫn', (
      tester,
    ) async {
      _view(tester, 412, 900);
      await _pumpHub(tester, _Api(), _org());
      expect(find.text('Chức danh/Phòng ban'), findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('meetingOrganizerRole')), matching: find.text('Giám đốc · Ban Giám đốc')), findsOneWidget);
      final organizer = tester.getRect(find.text('An Chủ Phòng').first);
      final role = tester.getRect(find.byKey(const Key('meetingOrganizerRole')));
      final title = tester.getRect(find.byKey(const Key('meetingTitle')));
      expect(organizer.top < role.top && role.top < title.top, isTrue, reason: 'Người tổ chức → Chức danh/Phòng ban → Tên cuộc họp');
      expect(find.byKey(const Key('meetingEndTime')), findsNothing, reason: 'không có giờ kết thúc');
      expect(find.text('Chưa mời ai'), findsOneWidget);
      final link = tester.getRect(find.byKey(const Key('meetingLink')));
      final invite = tester.getRect(find.byKey(const Key('meetingParticipants')));
      final members = tester.getRect(find.byKey(const Key('meetingMembers')));
      expect(invite.top, greaterThan(link.bottom), reason: 'hàng mời nằm dưới ô link trong khung');
      expect((invite.center.dy - members.center.dy).abs(), lessThan(1), reason: '"N thành viên" và nút Mời cùng một hàng');
      expect(invite.height, greaterThanOrEqualTo(44));
      expect(members.height, greaterThanOrEqualTo(44));
    });

    testWidgets('mời đông: tối đa 4 chip rồi "Xem thêm"; bấm "N thành viên" để ẩn/hiện chip', (tester) async {
      _view(tester, 412, 1200);
      await _pumpHub(tester, _Api(), _bigOrg());
      await _openPicker(tester);
      // Năm người ở năm phòng khác nhau, chức danh không đủ cả nhóm: năm chip người.
      for (var i = 0; i < 5; i++) {
        await tester.enterText(find.byKey(const Key('meetingPeopleSearch')), 'giang so $i');
        await tester.pump();
        await _tapKey(tester, 'meetingPersonRow-flat-p$i');
      }
      await _tapKey(tester, 'meetingPeopleDone');
      expect(find.text('5 thành viên'), findsOneWidget);
      expect(find.byKey(const Key('meetingChipsMore')), findsOneWidget);
      expect(find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('meetingChip-p:')), findsNWidgets(4));
      await _tapKey(tester, 'meetingChipsMore');
      expect(find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('meetingChip-p:')), findsNWidgets(5));
      await _tapKey(tester, 'meetingMembers');
      expect(find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('meetingChip-')), findsNothing);
      await _tapKey(tester, 'meetingMembers');
      expect(find.byKey(const Key('meetingChip-p:p0')), findsOneWidget);
    });

    testWidgets('tích cả phòng ban (kèm phòng con) và thêm phòng khác: đếm đúng, bỏ trùng, bỏ chính mình; chip gọn; gửi từng người', (tester) async {
      _view(tester, 412, 900);
      final api = _Api();
      await _pumpHub(tester, api, _org());
      await _openPicker(tester);
      await _tapKey(tester, 'meetingGroupCheck-u:k');
      expect(_sheetCount(tester), 'Đã chọn 5 người · sẽ mời 4 người');
      await _tapKey(tester, 'meetingGroupCheck-u:t');
      expect(_sheetCount(tester), 'Đã chọn 8 người · sẽ mời 7 người');
      await _tapKey(tester, 'meetingPeopleDone');
      expect(find.text('7 thành viên'), findsOneWidget);
      expect(find.text('Phòng Kỹ thuật · 4 người'), findsOneWidget);
      expect(find.text('Kế toán · 2 người'), findsOneWidget);
      expect(find.text('Khánh Thủ Quỹ'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('meetingTitle')), 'Họp liên phòng');
      await _tapKey(tester, 'meetingSubmit');
      expect(api.lastParticipants, hasLength(7));
      expect(api.lastParticipants, isNot(contains('me')));
      expect(api.lastParticipants!.toSet(), hasLength(7));
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('mở nhánh rồi tích phòng con: phòng cha thành "một phần"; tích chức danh chọn mọi người giữ chức danh', (tester) async {
      _view(tester, 412, 900);
      await _pumpHub(tester, _Api(), _org());
      await _openPicker(tester);
      expect(find.byKey(const Key('meetingGroupCheck-u:k1')), findsNothing);
      await _tapKey(tester, 'meetingGroupToggle-u:k');
      await _tapKey(tester, 'meetingGroupCheck-u:k1');
      expect(_sheetCount(tester), 'Đã chọn 2 người · sẽ mời 2 người');
      expect(tester.widget<Checkbox>(find.byKey(const Key('meetingGroupCheck-u:k'))).value, isNull);
      await _tapKey(tester, 'meetingGroupToggle-u:k');
      expect(find.byKey(const Key('meetingGroupCheck-u:k1')), findsNothing, reason: 'thu nhánh');
      await _tapKey(tester, 'meetingPeopleClear');
      await _tapKey(tester, 'meetingPeopleTabPositions');
      await _tapKey(tester, 'meetingGroupCheck-c:Kế toán');
      expect(_sheetCount(tester), 'Đã chọn 2 người · sẽ mời 2 người');
      await _tapKey(tester, 'meetingPeopleDone');
      expect(find.text('Kế toán · 2 người'), findsOneWidget);
    });

    testWidgets('bấm chip nhóm để bớt một người; nút bỏ cả nhóm', (tester) async {
      _view(tester, 412, 900);
      await _pumpHub(tester, _Api(), _org());
      await _openPicker(tester);
      await _tapKey(tester, 'meetingGroupCheck-u:k');
      await _tapKey(tester, 'meetingPeopleDone');
      expect(find.text('4 thành viên'), findsOneWidget);
      await _tapKey(tester, 'meetingChip-u:k');
      expect(find.text('Bình Kỹ Sư'), findsOneWidget);
      await tester.tap(find.byKey(const Key('meetingGroupMemberRemove-a1')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('meetingGroupMemberRemove-a1')), findsNothing);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      // Phòng Kỹ thuật không còn đủ: tách thành tổ Lắp đặt (đủ) + một người.
      expect(find.text('3 thành viên'), findsOneWidget);
      expect(find.text('Phòng Kỹ thuật · 4 người'), findsNothing);
      expect(find.text('Tổ Lắp đặt · 2 người'), findsOneWidget);
      expect(find.byKey(const Key('meetingChip-p:a4')), findsOneWidget);
      await _tapKey(tester, 'meetingChip-u:k1');
      await _tapKey(tester, 'meetingGroupRemoveAll');
      expect(find.text('Tổ Lắp đặt · 2 người'), findsNothing);
      expect(find.text('1 thành viên'), findsOneWidget);
      // Nút x trên chip bỏ người/nhóm ngay.
      await _tapKey(tester, 'meetingChipRemove-p:a4');
      expect(find.byKey(const Key('meetingChip-p:a4')), findsNothing);
    });

    testWidgets('tìm không dấu rồi "Chọn tất cả" chỉ chọn kết quả đang lọc; "Bỏ chọn tất cả" xoá hết', (tester) async {
      _view(tester, 412, 900);
      await _pumpHub(tester, _Api(), _org());
      await _openPicker(tester);
      await tester.enterText(find.byKey(const Key('meetingPeopleSearch')), 'ke toan');
      await tester.pump();
      expect(find.text('Chọn tất cả (2)'), findsOneWidget);
      await _tapKey(tester, 'meetingPeopleSelectAll');
      expect(_sheetCount(tester), 'Đã chọn 2 người · sẽ mời 2 người');
      await tester.enterText(find.byKey(const Key('meetingPeopleSearch')), '');
      await tester.pump();
      expect(find.text('Chọn tất cả (9)'), findsOneWidget);
      await _tapKey(tester, 'meetingPeopleClear');
      expect(_sheetCount(tester), 'Đã chọn 0 người · sẽ mời 0 người');
      // Huỷ: không đổi gì trên form.
      await _tapKey(tester, 'meetingPeopleSelectAll');
      await _tapKey(tester, 'meetingPeopleCancel');
      expect(find.text('Chưa mời ai'), findsOneWidget);
    });

    testWidgets('vượt 200 người: báo rõ, không cắt bớt, không tạo', (tester) async {
      _view(tester, 412, 900);
      final api = _Api();
      await _pumpHub(tester, api, _bigOrg(count: 205));
      await _openPicker(tester);
      await _tapKey(tester, 'meetingGroupCheck-u:L0');
      expect(_sheetCount(tester), 'Đã chọn 206 người · sẽ mời 205 người');
      await _tapKey(tester, 'meetingPeopleDone');
      expect(find.text('205 thành viên'), findsOneWidget);
      expect(find.text('Mỗi cuộc họp mời tối đa 200 người; hãy bớt 5 người.'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('meetingTitle')), 'Toàn công ty');
      await _tapKey(tester, 'meetingSubmit');
      expect(api.created, isEmpty);
    });
  });

  group('không vỡ giao diện', () {
    for (final width in [320.0, 360.0, 412.0, 600.0, 900.0]) {
      testWidgets('bảng chọn ở $width px: cây 8 tầng tên dài, 260 người, tìm, chọn/bỏ tất cả, bàn phím mở; nút Xong luôn thấy, vùng chạm ≥ 44', (tester) async {
        _view(tester, width, 640);
        final dir = MeetingPeopleDirectory.fromTree(_bigOrg());
        Set<String>? result;
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () async => result = await showMeetingPeopleSheet(context, directory: dir, initial: const {}, me: 'me'),
                    child: const Text('mở'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('mở'));
        await tester.pumpAndSettle();
        // Mở hết 8 tầng (phòng con nằm ngay dưới phòng cha).
        for (var i = 0; i < 8; i++) {
          await _tapKey(tester, 'meetingGroupToggle-u:L$i');
        }
        expect(tester.takeException(), isNull, reason: 'cây mở hết, rộng $width');
        await _tapKey(tester, 'meetingGroupCheck-u:L7');
        await _tapKey(tester, 'meetingPeopleTabPositions');
        await _tapKey(tester, 'meetingGroupToggle-c:${dir.positions.first}');
        await _tapKey(tester, 'meetingPeopleSelectAll');
        expect(_sheetCount(tester), 'Đã chọn 261 người · sẽ mời 260 người');
        await _tapKey(tester, 'meetingPeopleClear');
        // Bàn phím ảo mở khi gõ tìm.
        await tester.enterText(find.byKey(const Key('meetingPeopleSearch')), 'giang so 1');
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        addTearDown(tester.view.resetViewInsets);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'bàn phím mở, rộng $width');
        final done = tester.getRect(find.byKey(const Key('meetingPeopleDone')));
        expect(done.bottom, lessThanOrEqualTo(640 - 300 + 0.5), reason: 'Xong luôn thấy trên bàn phím, rộng $width');
        for (final key in ['meetingPeopleDone', 'meetingPeopleCancel', 'meetingPeopleSelectAll', 'meetingPeopleClear']) {
          final size = tester.getSize(find.byKey(Key(key)));
          expect(size.height, greaterThanOrEqualTo(44), reason: '$key cao ${size.height}, rộng $width');
        }
        await tester.tap(find.byKey(const Key('meetingPeopleSelectAll')));
        await tester.pump();
        await tester.tap(find.byKey(const Key('meetingPeopleDone')));
        await tester.pumpAndSettle();
        expect(result, isNotNull);
        expect(result!.length, greaterThan(1));
        expect(tester.takeException(), isNull);
      });

      testWidgets('form họp ở $width px với chip nhóm + chip người tên dài, báo vượt 200: không tràn, nút x ≥ 44', (tester) async {
        _view(tester, width, 1400);
        await _pumpHub(tester, _Api(), _bigOrg());
        await _openPicker(tester);
        await _tapKey(tester, 'meetingGroupToggle-u:L0');
        await _tapKey(tester, 'meetingGroupCheck-u:L1');
        await _tapKey(tester, 'meetingPersonRow-L0-p0');
        await _tapKey(tester, 'meetingPersonRow-L0-p8');
        await _tapKey(tester, 'meetingPeopleDone');
        expect(tester.takeException(), isNull, reason: 'chip nhóm, rộng $width');
        expect(find.textContaining('cấp 1 · 227 người'), findsOneWidget);
        expect(find.textContaining('cấp 0 · 2 người'), findsOneWidget);
        expect(find.text('229 thành viên'), findsOneWidget);
        expect(find.byKey(const Key('meetingParticipantsLimit')), findsOneWidget);
        final remove = tester.getSize(find.byKey(const Key('meetingChipRemove-up:L0')));
        expect(remove.width, greaterThanOrEqualTo(44));
        expect(remove.height, greaterThanOrEqualTo(44));
        // Mở danh sách thành viên của chip nhóm lớn.
        await _tapKey(tester, 'meetingChip-u:L1');
        expect(tester.takeException(), isNull, reason: 'danh sách thành viên chip, rộng $width');
        await _tapKey(tester, 'meetingGroupRemoveAll');
        expect(tester.takeException(), isNull);
      });
    }
  });
}
