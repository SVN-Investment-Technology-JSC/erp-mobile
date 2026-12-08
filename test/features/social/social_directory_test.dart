// Danh bạ nhân viên của Mạng nội bộ: model, tìm/lọc/nhóm và màn hình (service giả).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/social/data/models/social_directory_models.dart';
import 'package:power_quality_analysis/features/social/presentation/screens/social_directory_screen.dart';

SocialDirectoryPerson p(
  String id,
  String name, {
  String? unit,
  String? position,
  String? phone,
  String? email,
  String? code,
}) => SocialDirectoryPerson(
  userId: id,
  name: name,
  unitName: unit,
  position: position,
  phone: phone,
  email: email,
  employeeCode: code,
);

final people = <SocialDirectoryPerson>[
  p('1', 'Nguyễn Đăng Khoa', unit: 'Phòng Kỹ thuật', position: 'Kỹ sư', phone: '0901 234 567', email: 'khoa@savina.vn', code: 'NV001'),
  p('2', 'Trần Thị Bích', unit: 'Phòng Kế toán', position: 'Kế toán trưởng', phone: '+84 912 000 111', code: 'NV002'),
  p('3', 'Lê Văn An', unit: 'Phòng Kỹ thuật', position: 'Trưởng phòng', phone: '0988.777.666', code: 'NV003'),
  p('4', 'Phạm Minh Đức', phone: '0933-444-555'),
  p('5', 'Hoàng Thị Cúc', unit: 'Phòng Kế toán', position: 'Kế toán viên'),
];

void main() {
  group('SocialDirectory.fromJson', () {
    test('đọc đủ trường, nhận cả bao bì data lẫn không bao bì', () {
      final json = {
        'people': [
          {
            'userId': 'u1',
            'displayName': '  Nguyễn   Văn A ',
            'employeeCode': 'NV01',
            'position': 'Kỹ sư',
            'unitName': 'Phòng IT',
            'phone': '0901234567',
            'email': 'a@x.vn',
          },
        ],
        'generatedAt': '2026-12-08T01:00:00Z',
      };
      for (final root in [json, {'data': json}]) {
        final dir = SocialDirectory.fromJson(root);
        expect(dir.people, hasLength(1));
        final person = dir.people.single;
        expect(person.name, 'Nguyễn Văn A');
        expect(person.unitName, 'Phòng IT');
        expect(person.subtitle, 'Kỹ sư · Phòng IT');
        expect(person.hasPhone, isTrue);
        expect(dir.generatedAt, isNotNull);
      }
    });

    test('thiếu trường, null, rỗng, sai kiểu thì bỏ qua chứ không lỗi', () {
      final dir = SocialDirectory.fromJson({
        'data': {
          'people': [
            {'userId': 'u1', 'displayName': 'An', 'phone': null, 'unitName': '   ', 'email': 5},
            {'userId': '', 'displayName': ''},
            'rác',
            null,
            {'displayName': 'Chỉ có tên'},
          ],
          'generatedAt': 'không phải ngày',
        },
      });
      expect(dir.people.map((e) => e.name), ['An', 'Chỉ có tên']);
      expect(dir.people.first.phone, isNull);
      expect(dir.people.first.unitName, isNull);
      expect(dir.people.first.hasPhone, isFalse);
      expect(dir.generatedAt, isNull);
    });

    test('dữ liệu không phải bản đồ thì trả danh bạ rỗng', () {
      expect(SocialDirectory.fromJson(null).people, isEmpty);
      expect(SocialDirectory.fromJson('x').people, isEmpty);
      expect(SocialDirectory.fromJson({'people': 'x'}).people, isEmpty);
    });

    test('số không có chữ số không tính là có số; số để gọi bỏ ký tự thừa', () {
      expect(p('1', 'A', phone: '---').hasPhone, isFalse);
      expect(p('1', 'A', phone: '(090) 123-4567').dialNumber, '0901234567');
      expect(p('1', 'A', phone: '+84 90 123 4567').dialNumber, '+84901234567');
    });
  });

  group('tìm và lọc', () {
    test('bỏ dấu tiếng Việt', () {
      expect(socialDirectoryFold('Nguyễn Đăng Khoa'), 'nguyen dang khoa');
      expect(socialDirectoryFilter(people, query: 'dang khoa').map((e) => e.userId), ['1']);
      expect(socialDirectoryFilter(people, query: 'KE TOAN').map((e) => e.userId), ['2', '5']);
    });

    test('mọi từ phải khớp, không cần đúng thứ tự', () {
      expect(socialDirectoryFilter(people, query: 'khoa nguyen').map((e) => e.userId), ['1']);
      expect(socialDirectoryFilter(people, query: 'khoa bich'), isEmpty);
    });

    test('tìm theo chức danh, mã nhân viên, email', () {
      expect(socialDirectoryFilter(people, query: 'truong phong ky thuat').map((e) => e.userId), ['3']);
      expect(socialDirectoryFilter(people, query: 'nv002').map((e) => e.userId), ['2']);
      expect(socialDirectoryFilter(people, query: 'khoa@savina').map((e) => e.userId), ['1']);
    });

    test('ô tìm toàn số thì khớp số điện thoại, bỏ qua khoảng trắng, chấm, gạch, +84', () {
      expect(socialDirectoryFilter(people, query: '0901234').map((e) => e.userId), ['1']);
      expect(socialDirectoryFilter(people, query: '090 123').map((e) => e.userId), ['1']);
      expect(socialDirectoryFilter(people, query: '988-777').map((e) => e.userId), ['3']);
      expect(socialDirectoryFilter(people, query: '912000').map((e) => e.userId), ['2']);
      expect(socialDirectoryFilter(people, query: '+84 912').map((e) => e.userId), ['2']);
      expect(socialDirectoryFilter(people, query: '933 444').map((e) => e.userId), ['4']);
    });

    test('người chưa có số không bị khớp nhầm bởi ô tìm số', () {
      expect(socialDirectoryFilter(people, query: '0901').any((e) => e.userId == '5'), isFalse);
    });

    test('ô tìm trống trả tất cả; lọc phòng ban kết hợp ô tìm', () {
      expect(socialDirectoryFilter(people, query: '  '), hasLength(5));
      expect(socialDirectoryFilter(people, unit: 'Phòng Kế toán').map((e) => e.userId), ['2', '5']);
      expect(socialDirectoryFilter(people, query: 'bich', unit: 'Phòng Kế toán').map((e) => e.userId), ['2']);
      expect(socialDirectoryFilter(people, unit: socialDirectoryNoUnit).map((e) => e.userId), ['4']);
    });
  });

  group('nhóm', () {
    test('đếm phòng ban: đông trước, chưa có phòng ban cuối', () {
      final counts = socialDirectoryUnitCounts(people);
      expect(counts.map((e) => '${e.key}:${e.value}'), [
        'Phòng Kế toán:2',
        'Phòng Kỹ thuật:2',
        '$socialDirectoryNoUnit:1',
      ]);
    });

    test('nhóm theo phòng ban, trong nhóm sắp theo tên gọi', () {
      final groups = socialDirectoryGroups(people, SocialDirectoryGrouping.unit);
      expect(groups.map((g) => g.title), ['Phòng Kế toán', 'Phòng Kỹ thuật', socialDirectoryNoUnit]);
      // Bích (B) trước Cúc (C); An (A) trước Khoa (K).
      expect(groups[0].people.map((e) => e.name), ['Trần Thị Bích', 'Hoàng Thị Cúc']);
      expect(groups[1].people.map((e) => e.name), ['Lê Văn An', 'Nguyễn Đăng Khoa']);
    });

    test('nhóm A–Z theo chữ cái đầu của tên gọi, Đ gộp vào D, ký tự lạ vào #', () {
      final groups = socialDirectoryGroups([...people, p('9', '123 ???')], SocialDirectoryGrouping.letter);
      expect(groups.map((g) => g.title), ['A', 'B', 'C', 'D', 'K', '#']);
      expect(groups[3].people.single.name, 'Phạm Minh Đức');
      expect(socialDirectoryLetter(p('x', 'Đỗ Văn Đạt')), 'D');
    });

    test('nhóm rỗng khi không có ai', () {
      expect(socialDirectoryGroups(const [], SocialDirectoryGrouping.unit), isEmpty);
    });
  });

  group('SocialDirectoryScreen', () {
    Future<void> pumpScreen(
      WidgetTester tester, {
      required SocialDirectoryLoader loader,
      SocialDirectoryLauncher? launcher,
      SocialDirectoryChatOpener? chatOpener,
    }) async {
      tester.view.physicalSize = const Size(420, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(
        MaterialApp(
          home: SocialDirectoryScreen(loader: loader, launcher: launcher, chatOpener: chatOpener),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
    }

    SocialDirectoryLoader fixed([List<SocialDirectoryPerson>? data]) =>
        ({bool force = false}) async => SocialDirectory(people: data ?? people);

    testWidgets('hiện người, số điện thoại, phòng ban và số lượng', (tester) async {
      await pumpScreen(tester, loader: fixed());
      expect(find.text('Danh bạ'), findsOneWidget);
      expect(find.text('Nguyễn Đăng Khoa'), findsOneWidget);
      expect(find.text('0901 234 567'), findsOneWidget);
      expect(find.text('5 người'), findsOneWidget);
      expect(find.text('Phòng Kế toán · 2'), findsOneWidget);
      expect(find.text('Tất cả · 5'), findsOneWidget);
      expect(find.text('Chưa cập nhật số điện thoại'), findsOneWidget);
    });

    testWidgets('tìm tức thì không dấu và theo số điện thoại', (tester) async {
      await pumpScreen(tester, loader: fixed());
      await tester.enterText(find.byKey(const Key('directorySearch')), 'dang khoa');
      await tester.pump();
      expect(find.text('Nguyễn Đăng Khoa'), findsOneWidget);
      expect(find.text('Trần Thị Bích'), findsNothing);
      expect(find.text('1 người'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('directorySearch')), '912 000');
      await tester.pump();
      expect(find.text('Trần Thị Bích'), findsOneWidget);
      expect(find.text('Nguyễn Đăng Khoa'), findsNothing);

      await tester.enterText(find.byKey(const Key('directorySearch')), 'khongco');
      await tester.pump();
      expect(find.text('Không tìm thấy ai phù hợp.'), findsOneWidget);
    });

    testWidgets('lọc theo phòng ban bằng chip', (tester) async {
      await pumpScreen(tester, loader: fixed());
      await tester.tap(find.text('Phòng Kế toán · 2'));
      await tester.pump();
      expect(find.text('Trần Thị Bích'), findsOneWidget);
      expect(find.text('Hoàng Thị Cúc'), findsOneWidget);
      expect(find.text('Nguyễn Đăng Khoa'), findsNothing);
      expect(find.text('2 người'), findsOneWidget);
      await tester.tap(find.text('Tất cả · 5'));
      await tester.pump();
      expect(find.text('Nguyễn Đăng Khoa'), findsOneWidget);
    });

    testWidgets('chuyển sang nhóm A–Z hiện tiêu đề chữ cái', (tester) async {
      await pumpScreen(tester, loader: fixed());
      await tester.tap(find.text('A–Z'));
      await tester.pump();
      expect(find.text('A'), findsOneWidget);
      expect(find.text('B'), findsOneWidget);
    });

    testWidgets('nút gọi ở dòng: mở tel với số đã chuẩn hoá; người chưa có số bị vô hiệu', (tester) async {
      final opened = <Uri>[];
      await pumpScreen(
        tester,
        loader: fixed(),
        launcher: (uri) async {
          opened.add(uri);
          return true;
        },
      );
      await tester.tap(find.byKey(const Key('call-1')));
      await tester.pump();
      expect(opened.single.toString(), 'tel:0901234567');

      final disabled = tester.widget<IconButton>(find.byKey(const Key('call-5')));
      expect(disabled.onPressed, isNull);
    });

    testWidgets('bấm dòng mở thẻ chi tiết; gọi, SMS, email; người chưa có số không gọi được', (tester) async {
      final opened = <Uri>[];
      await pumpScreen(
        tester,
        loader: fixed(),
        launcher: (uri) async {
          opened.add(uri);
          return true;
        },
      );
      await tester.tap(find.text('Nguyễn Đăng Khoa'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Mã nhân viên NV001'), findsOneWidget);
      expect(find.text('khoa@savina.vn'), findsWidgets);
      expect(find.byKey(const Key('sheetEmail')), findsOneWidget);

      await tester.tap(find.byKey(const Key('sheetSms')));
      await tester.pump(const Duration(milliseconds: 400));
      expect(opened.single.toString(), 'sms:0901234567');

      await tester.tap(find.text('Hoàng Thị Cúc'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Chưa có số để gọi'), findsOneWidget);
      final call = tester.widget<FilledButton>(find.byKey(const Key('sheetCall')));
      expect(call.onPressed, isNull);
      expect(find.byKey(const Key('sheetEmail')), findsNothing);
    });

    testWidgets('lỗi tải lần đầu hiện thông báo và Thử lại gọi lại máy chủ', (tester) async {
      var calls = 0;
      await pumpScreen(
        tester,
        loader: ({bool force = false}) async {
          calls++;
          if (calls == 1) throw Exception('mất mạng');
          return SocialDirectory(people: people);
        },
      );
      expect(find.text('Không tải được danh bạ.'), findsOneWidget);
      await tester.tap(find.text('Thử lại'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(calls, 2);
      expect(find.text('Nguyễn Đăng Khoa'), findsOneWidget);
    });

    testWidgets('danh bạ rỗng hiện dòng báo rỗng', (tester) async {
      await pumpScreen(tester, loader: fixed(const []));
      expect(find.text('Chưa có nhân viên nào trong danh bạ.'), findsOneWidget);
    });

    testWidgets('máy nhỏ chữ to không tràn', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(size: Size(320, 640), textScaler: TextScaler.linear(1.6)),
            child: SocialDirectoryScreen(loader: fixed()),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull);
    });
  });
}
