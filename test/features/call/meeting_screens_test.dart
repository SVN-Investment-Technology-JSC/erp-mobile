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

  @override
  Future<MeetingInfo> create({required String title, DateTime? scheduledAt, String? description}) async {
    created.add(title);
    return MeetingInfo(id: 'new', code: 'newcode1234', title: title.trim(), createdBy: 'me', scheduledAt: scheduledAt);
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
}
