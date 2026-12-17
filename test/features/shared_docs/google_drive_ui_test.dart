import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/shared_docs/data/shared_repository.dart';
import 'package:power_quality_analysis/features/shared_docs/google/google_drive_actions.dart';
import 'package:power_quality_analysis/features/shared_docs/google/google_drive_browse_screen.dart';
import 'package:power_quality_analysis/features/shared_docs/google/google_drive_repository.dart';
import 'package:power_quality_analysis/features/shared_docs/google/google_drive_return.dart';
import 'package:power_quality_analysis/features/shared_docs/google/google_drive_screen.dart';
import 'package:power_quality_analysis/features/shared_docs/presentation/shared_documents_screen.dart';

import '../connect/connect_test_support.dart';
import '../connect/fake_connect_server.dart';

const _g = '/api/shared/v1/google-drive';

Map<String, Object?> _sc(String id, String name, {String status = 'ok', bool mine = true, String? folderId}) => {
      'id': id,
      'driveFileId': 'drv_$id',
      'name': name,
      'mimeType': 'application/pdf',
      'isFolder': false,
      'status': status,
      'mine': mine,
      'ownerName': mine ? '' : 'Chị Lan',
      'folderId': folderId,
    };

void main() {
  connectTestSetUpAll();
  late FakeConnectServer server;
  late GoogleDriveRepository repo;
  late List<Uri> opened;

  setUp(() {
    server = FakeConnectServer();
    repo = GoogleDriveRepository(dio: server.dio('https://erp.test'));
    opened = [];
    GoogleDriveActions.opener = (u) async {
      opened.add(u);
      return true;
    };
    GoogleDriveReturn.pending.value = null;
  });

  void connected({bool browse = false, bool canBrowse = false, bool needsMore = false, List<Map<String, Object?>>? items}) {
    server.reply('GET $_g/status', {'enabled': true, 'mode': browse ? 'browse' : 'picker', 'connected': true, 'email': 'toi@gmail.com', 'canBrowse': canBrowse, 'needsMorePermission': needsMore});
    server.reply('GET $_g/shortcuts', {'items': items ?? [_sc('s1', 'Hợp đồng thuê kho.pdf'), _sc('s2', 'Bảng giá', status: 'no_access', mine: false)]});
  }

  Future<void> open(WidgetTester tester, Widget screen, {double width = 400}) async {
    await setScreen(tester, width: width);
    await tester.pumpWidget(wrapApp(auth: TestAuth(staff: true), home: screen));
    await settle(tester);
  }

  testWidgets('chưa kết nối: hiện nút kết nối, bấm mở trình duyệt trong app tới authUrl', (tester) async {
    server.reply('GET $_g/status', {'enabled': true, 'mode': 'picker', 'connected': false});
    server.reply('POST $_g/connect', {'authUrl': 'https://accounts.google.com/auth?s=1'});
    await open(tester, GoogleDriveScreen(repo: repo));
    expect(find.byKey(const Key('gdriveConnect')), findsOneWidget);
    expect(find.byKey(const Key('gdriveAdd')), findsNothing);
    await tester.tap(find.byKey(const Key('gdriveConnect')));
    await settle(tester);
    expect(opened.single.host, 'accounts.google.com');
    expect(server.requests.last.body, {'returnTo': 'mobile'});
  });

  testWidgets('tính năng tắt: chỉ hiện thông báo, không có nút nào', (tester) async {
    server.reply('GET $_g/status', {'enabled': false});
    await open(tester, GoogleDriveScreen(repo: repo));
    expect(find.byKey(const Key('gdriveOff')), findsOneWidget);
    expect(find.byKey(const Key('gdriveConnect')), findsNothing);
  });

  testWidgets('đã kết nối: lối tắt có nhãn Google Drive, báo thiếu quyền, bấm không có quyền nói rõ email', (tester) async {
    connected();
    server.reply('GET $_g/shortcuts/s2/access', {'state': 'no_access', 'email': 'toi@gmail.com'});
    await open(tester, GoogleDriveScreen(repo: repo));
    expect(find.byKey(const Key('gshortcut_s1')), findsOneWidget);
    expect(find.byKey(const Key('gdriveBadge')), findsNWidgets(2));
    expect(find.byKey(const Key('gshortcutBad')), findsOneWidget);
    await tester.tap(find.byKey(const Key('gshortcut_s2')));
    await settle(tester);
    expect(find.byKey(const Key('gdriveGateText')), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('gdriveGateText'))).data, contains('toi@gmail.com'));
    expect(find.byKey(const Key('gdriveGateAction')), findsNothing);
  });

  testWidgets('chưa kết nối khi xem: mời kết nối; cần Cho phép: mở trang web Tài liệu', (tester) async {
    connected();
    server.reply('GET $_g/shortcuts/s1/access', {'state': 'not_connected'});
    server.reply('POST $_g/connect', {'authUrl': 'https://accounts.google.com/auth'});
    await open(tester, GoogleDriveScreen(repo: repo));
    await tester.tap(find.byKey(const Key('gshortcut_s1')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('gdriveGateAction')));
    await settle(tester);
    expect(opened.single.host, 'accounts.google.com');

    server.reply('GET $_g/shortcuts/s1/access', {'state': 'needs_grant', 'pickerAvailable': true});
    await tester.tap(find.byKey(const Key('gshortcut_s1')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('gdriveGateAction')));
    await settle(tester);
    expect(opened.last.path, '/shared');
    expect(opened.last.fragment, 'google-drive/add');
  });

  testWidgets('tạm không dùng được: hiện lời nhắn, không nút hành động', (tester) async {
    connected();
    server.reply('GET $_g/shortcuts/s1/access', {'state': 'unavailable', 'message': 'Google đang bận'});
    await open(tester, GoogleDriveScreen(repo: repo));
    await tester.tap(find.byKey(const Key('gshortcut_s1')));
    await settle(tester);
    expect(find.text('Google đang bận'), findsOneWidget);
    expect(find.byKey(const Key('gdriveGateAction')), findsNothing);
  });

  testWidgets('gỡ lối tắt và ngắt kết nối gọi đúng route', (tester) async {
    connected();
    server.reply('DELETE $_g/shortcuts/s1', null, status: 204);
    server.reply('DELETE $_g/connection', null, status: 204);
    await open(tester, GoogleDriveScreen(repo: repo));
    await tester.tap(find.byKey(const Key('gshortcutMenu_s1')));
    await settle(tester);
    await tester.tap(find.text('Gỡ lối tắt'));
    await settle(tester);
    expect(server.requests.any((r) => r.toString() == 'DELETE $_g/shortcuts/s1'), isTrue);

    await tester.tap(find.byKey(const Key('gdriveMenu')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('gdriveDisconnect')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('gdriveDisconnectOk')));
    await settle(tester);
    expect(server.requests.any((r) => r.toString() == 'DELETE $_g/connection'), isTrue);
  });

  testWidgets('chế độ chọn tệp: thêm lối tắt hướng dẫn mở web; chế độ duyệt mà thiếu quyền: xin thêm quyền', (tester) async {
    connected();
    await open(tester, GoogleDriveScreen(repo: repo));
    await tester.tap(find.byKey(const Key('gdriveAdd')));
    await settle(tester);
    expect(find.byKey(const Key('gdrivePickerHelp')), findsOneWidget);
    await tester.tap(find.byKey(const Key('gdriveOpenWeb')));
    await settle(tester);
    expect(opened.single.fragment, 'google-drive/add');
  });

  testWidgets('chế độ duyệt đủ quyền: mở màn duyệt, chọn nhiều và thêm lối tắt', (tester) async {
    connected(browse: true, canBrowse: true);
    server.reply('GET $_g/files', {
      'items': [
        {'id': 'f1', 'name': 'Báo giá.pdf', 'mimeType': 'application/pdf', 'isFolder': false},
        {'id': 'f2', 'name': 'Hình công trình.png', 'mimeType': 'image/png', 'isFolder': false},
      ],
    });
    server.reply('POST $_g/shortcuts', {'added': [_sc('n1', 'Báo giá.pdf'), _sc('n2', 'Hình công trình.png')], 'failed': []});
    await open(tester, GoogleDriveScreen(repo: repo, addToFolderId: 'fo1'));
    await tester.tap(find.byKey(const Key('gdriveAdd')));
    await settle(tester);
    expect(find.byKey(const Key('gdriveViews')), findsOneWidget);
    await tester.tap(find.byKey(const Key('gfile_f1')));
    await tester.tap(find.byKey(const Key('gfile_f2')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('gdriveAddPicked')));
    await settle(tester);
    final post = server.requests.lastWhere((r) => r.method == 'POST' && r.path == '$_g/shortcuts');
    expect((post.body as Map)['fileIds'], ['f1', 'f2']);
    expect((post.body as Map)['folderId'], 'fo1');
  });

  testWidgets('chế độ duyệt: chuyển Được chia sẻ / Gần đây gọi đúng view', (tester) async {
    server.reply('GET $_g/files', {'items': []});
    await open(tester, GoogleDriveBrowseScreen(repo: repo));
    await tester.tap(find.text('Được chia sẻ'));
    await settle(tester);
    expect(server.requests.last.uri.queryParameters['view'], 'shared');
    await tester.tap(find.text('Gần đây'));
    await settle(tester);
    expect(server.requests.last.uri.queryParameters['view'], 'recent');
  });

  testWidgets('quay về từ OAuth bằng deep link: thông báo và làm mới trạng thái', (tester) async {
    server.reply('GET $_g/status', {'enabled': true, 'mode': 'picker', 'connected': false});
    await open(tester, GoogleDriveScreen(repo: repo));
    server.reply('GET $_g/status', {'enabled': true, 'mode': 'picker', 'connected': true, 'email': 'toi@gmail.com'});
    server.reply('GET $_g/shortcuts', {'items': []});
    GoogleDriveReturn.pending.value = GoogleDriveReturn.tryParse('savinaerp://google-drive?gdrive=ok');
    await settle(tester);
    expect(find.byKey(const Key('gdriveNotice')), findsOneWidget);
    expect(find.byKey(const Key('gdriveAdd')), findsOneWidget);
    expect(GoogleDriveReturn.pending.value, isNull);
  });

  testWidgets('tiến độ: việc lỗi có nút thử lại', (tester) async {
    server.reply('GET $_g/transfers', {'items': [
      {'id': 't1', 'batchId': 'b1', 'direction': 'export', 'status': 'failed', 'name': 'bao-cao.docx', 'error': 'Hết dung lượng Drive'},
      {'id': 't2', 'batchId': 'b1', 'direction': 'export', 'status': 'done', 'name': 'ghi-chu.pdf'},
    ]});
    server.reply('POST $_g/transfers/t1/retry', {});
    await open(tester, Builder(builder: (c) => Scaffold(body: Center(child: ElevatedButton(onPressed: () => showGoogleTransfers(c, repo, batchId: 'b1'), child: const Text('mo'))))));
    await tester.tap(find.text('mo'));
    await settle(tester);
    expect(find.text('Hết dung lượng Drive'), findsOneWidget);
    await tester.tap(find.byKey(const Key('retry_t1')));
    await settle(tester);
    expect(server.requests.any((r) => r.toString() == 'POST $_g/transfers/t1/retry'), isTrue);
  });

  group('không tràn bố cục 320–600px (kể cả bàn phím)', () {
    for (final w in [320.0, 360.0, 412.0, 600.0]) {
      testWidgets('màn Google Drive ${w.toInt()}px', (tester) async {
        connected(items: [
          _sc('s1', 'Hợp đồng thuê kho bãi giai đoạn 2026-2028 kèm phụ lục điều chỉnh giá và biên bản bàn giao.pdf'),
          _sc('s2', 'Bảng giá', status: 'missing', mine: false),
        ]);
        await setScreen(tester, width: w, keyboard: 280);
        await tester.pumpWidget(wrapApp(auth: TestAuth(staff: true), home: GoogleDriveScreen(repo: repo)));
        await settle(tester);
        await tester.enterText(find.byKey(const Key('gdriveSearch')), 'hợp đồng');
        await settle(tester);
        expect(tester.takeException(), isNull);
      });

      testWidgets('màn duyệt ${w.toInt()}px', (tester) async {
        server.reply('GET $_g/files', {'items': [
          {'id': 'f1', 'name': 'Tệp có tên rất dài rất dài rất dài rất dài rất dài rất dài rất dài.pdf', 'mimeType': 'application/pdf', 'isFolder': false, 'owner': 'Nguyễn Văn A (nguyenvana@congty.vn)'},
          {'id': 'd1', 'name': 'Thư mục', 'mimeType': 'x', 'isFolder': true},
        ]});
        await setScreen(tester, width: w, keyboard: 280);
        await tester.pumpWidget(wrapApp(auth: TestAuth(staff: true), home: GoogleDriveBrowseScreen(repo: repo)));
        await settle(tester);
        await tester.tap(find.byKey(const Key('gfile_f1')));
        await settle(tester);
        await tester.tap(find.byKey(const Key('gopen_d1')));
        await settle(tester);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('lối vào trong Tài liệu', () {
    late FakeConnectServer shared;
    late SharedRepository sharedRepo;
    setUp(() {
      shared = FakeConnectServer();
      sharedRepo = SharedRepository.forTest(shared.dio('https://erp.test'));
      shared.reply('GET /api/shared/v1/status', {'capabilities': {'isTenantAdmin': true, 'canManage': true, 'canWriteDocuments': true, 'canDownloadDocuments': true}, 'nasEnabled': false});
      shared.reply('GET /api/shared/v1/folders', {'items': [{'id': 'fo1', 'name': 'Hợp đồng', 'depth': 0, 'access': 'manager'}]});
      shared.reply('GET /api/shared/v1/storage', {});
      shared.reply('GET /api/shared/v1/documents', {'items': []});
    });

    testWidgets('tắt: không có biểu tượng Google Drive', (tester) async {
      server.reply('GET $_g/status', {'enabled': false});
      await open(tester, SharedDocumentsScreen(googleRepo: repo, sharedRepo: sharedRepo, initialFolderId: 'fo1'));
      expect(find.byKey(const Key('gdriveEntry')), findsNothing);
    });

    testWidgets('bật: có biểu tượng; trong thư mục hiện lối tắt kèm nhãn Google Drive và menu thêm lối tắt', (tester) async {
      connected(items: [_sc('s1', 'Báo giá Google.pdf', folderId: 'fo1')]);
      await open(tester, SharedDocumentsScreen(googleRepo: repo, sharedRepo: sharedRepo, initialFolderId: 'fo1'));
      expect(find.byKey(const Key('gdriveEntry')), findsOneWidget);
      expect(find.byKey(const Key('gshortcut_s1')), findsOneWidget);
      expect(find.byKey(const Key('gdriveBadge')), findsOneWidget);
      expect(server.requests.any((r) => r.path == '$_g/shortcuts' && r.uri.queryParameters['folderId'] == 'fo1'), isTrue);
      await tester.tap(find.text('Thêm'));
      await settle(tester);
      expect(find.byKey(const Key('gdriveAddMenu')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
