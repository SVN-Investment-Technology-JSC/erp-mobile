import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/shared_docs/google/google_drive_models.dart';
import 'package:power_quality_analysis/features/shared_docs/google/google_drive_repository.dart';
import 'package:power_quality_analysis/features/shared_docs/google/google_drive_return.dart';

import '../connect/fake_connect_server.dart';

const _root = '/api/shared/v1/google-drive';

void main() {
  late FakeConnectServer server;
  late GoogleDriveRepository repo;

  setUp(() {
    server = FakeConnectServer();
    repo = GoogleDriveRepository(dio: server.dio('https://erp.test'));
  });

  test('status: đọc cờ bật/kết nối/duyệt; mọi lỗi (kể cả 404 tắt) coi như TẮT', () async {
    server.reply('GET $_root/status', {'enabled': true, 'mode': 'browse', 'connected': true, 'email': 'a@x.vn', 'canBrowse': true, 'needsMorePermission': false});
    final st = await repo.status();
    expect(st.enabled, isTrue);
    expect(st.mode, GoogleDriveMode.browse);
    expect(st.canBrowse, isTrue);
    expect(st.email, 'a@x.vn');

    server.reply('GET $_root/status', {'code': 'GOOGLE_DRIVE_DISABLED', 'message': 'Tắt'}, status: 404);
    expect((await repo.status()).enabled, isFalse);
    server.offline = true;
    expect((await repo.status()).enabled, isFalse);
  });

  test('connect/disconnect: body returnTo=mobile, level=readonly khi xin thêm quyền', () async {
    server.reply('POST $_root/connect', {'authUrl': 'https://accounts.google.com/o/oauth2/auth?x=1'});
    server.reply('DELETE $_root/connection', null, status: 204);
    expect(await repo.connect(), startsWith('https://accounts.google.com'));
    expect(server.requests.last.body, {'returnTo': 'mobile'});
    await repo.connect(readonly: true);
    expect(server.requests.last.body, {'returnTo': 'mobile', 'level': 'readonly'});
    await repo.disconnect();
    expect(server.requests.last.toString(), 'DELETE $_root/connection');
  });

  test('duyệt (chế độ B): view/parentId/q/pageToken đi đúng query', () async {
    server.reply('GET $_root/files', {
      'items': [
        {'id': 'f1', 'name': 'Báo giá', 'mimeType': 'application/pdf', 'isFolder': false, 'owner': 'An'},
        {'id': 'd1', 'name': 'Thư mục', 'mimeType': 'application/vnd.google-apps.folder', 'isFolder': true},
      ],
      'nextPageToken': 'T2',
    });
    final l = await repo.files(view: 'shared', parentId: 'd0', q: ' báo ', pageToken: 'T1');
    expect(l.items.length, 2);
    expect(l.items.last.isFolder, isTrue);
    expect(l.nextPageToken, 'T2');
    expect(server.requests.last.uri.queryParameters, {'view': 'shared', 'parentId': 'd0', 'q': 'báo', 'pageToken': 'T1'});
  });

  test('lối tắt: liệt kê theo thư mục, thêm (không sao chép), chuyển, gỡ, kiểm tra lại', () async {
    server.reply('GET $_root/shortcuts', {
      'items': [
        {'id': 's1', 'driveFileId': 'f1', 'name': 'Hợp đồng', 'mimeType': 'application/pdf', 'isFolder': false, 'status': 'no_access', 'mine': true, 'ownerName': 'An'},
      ],
    });
    final list = await repo.shortcuts(folderId: 'fo1', q: 'hợp');
    expect(list.single.status, GoogleShortcutStatus.noAccess);
    expect(list.single.mine, isTrue);
    expect(server.requests.last.uri.queryParameters, {'folderId': 'fo1', 'q': 'hợp'});

    server.reply('POST $_root/shortcuts', {'added': [{'id': 's2', 'driveFileId': 'f2', 'name': 'B', 'mimeType': 'x', 'isFolder': false}], 'failed': [{'fileId': 'f3', 'message': 'Không có quyền'}]});
    final r = await repo.addShortcuts(['f2', 'f3'], folderId: 'fo1');
    expect(server.requests.last.body, {'fileIds': ['f2', 'f3'], 'folderId': 'fo1'});
    expect(r.added.single.id, 's2');
    expect(r.failed.single.message, 'Không có quyền');

    server.reply('PATCH $_root/shortcuts/s2', {});
    await repo.moveShortcut('s2', null);
    expect(server.requests.last.body, {'folderId': null});
    server.reply('DELETE $_root/shortcuts/s2', null, status: 204);
    await repo.removeShortcut('s2');
    server.reply('POST $_root/shortcuts/refresh', {});
    await repo.refreshShortcuts(ids: ['s1']);
    expect(server.requests.last.body, {'ids': ['s1']});
  });

  test('quyền xem: ok / not_connected / no_access / needs_grant / unavailable', () async {
    GoogleDriveViewAccess parse(Map<String, Object?> j) => GoogleDriveViewAccess.fromJson(j);
    expect(parse({'state': 'ok', 'preview': {'fileName': 'a.pdf', 'contentType': 'application/pdf', 'isGoogleApp': false}}).state, GoogleViewState.ok);
    expect(parse({'state': 'not_connected'}).state, GoogleViewState.notConnected);
    final na = parse({'state': 'no_access', 'email': 'a@x.vn'});
    expect(na.state, GoogleViewState.noAccess);
    expect(na.email, 'a@x.vn');
    expect(parse({'state': 'needs_grant', 'pickerAvailable': true}).state, GoogleViewState.needsGrant);
    expect(parse({'state': 'whatever'}).state, GoogleViewState.unavailable);

    server.reply('GET $_root/shortcuts/s1/access', {'state': 'needs_grant'});
    expect((await repo.access('s1')).state, GoogleViewState.needsGrant);
  });

  test('nội dung: mode preview/download, format; lỗi JSON trong thân byte được đọc đúng mã', () async {
    server.on('GET $_root/shortcuts/s1/content', (_) => const FakeReply(200, {'ok': true}));
    final bytes = await repo.content('s1', download: true, format: 'pdf');
    expect(bytes, isNotEmpty);
    expect(server.requests.last.uri.queryParameters, {'mode': 'download', 'format': 'pdf'});
    await repo.content('s1');
    expect(server.requests.last.uri.queryParameters, {'mode': 'preview'});

    final codes = {
      'GOOGLE_DRIVE_NOT_CONNECTED': (GoogleDriveException e) => e.notConnected,
      'GOOGLE_DRIVE_NEEDS_GRANT': (GoogleDriveException e) => e.needsGrant,
      'GOOGLE_DRIVE_NO_ACCESS': (GoogleDriveException e) => e.noAccess,
      'GOOGLE_DRIVE_TOO_LARGE': (GoogleDriveException e) => e.tooLarge,
      'GOOGLE_DRIVE_UNAVAILABLE': (GoogleDriveException e) => e.unavailable,
    };
    for (final c in codes.entries) {
      server.reply('GET $_root/shortcuts/s1/content', {'statusCode': 403, 'code': c.key, 'message': 'Lỗi ${c.key}'}, status: 403);
      try {
        await repo.content('s1');
        fail('phải ném');
      } on GoogleDriveException catch (e) {
        expect(c.value(e), isTrue, reason: c.key);
        expect(e.message, 'Lỗi ${c.key}');
        expect(e.status, 403);
      }
    }
  });

  test('nhập bản sao / xuất lên Drive / tiến độ / thử lại / dọn', () async {
    server.reply('POST $_root/imports', {'items': [{'id': 't1', 'batchId': 'b1', 'direction': 'import', 'status': 'queued', 'name': 'a.pdf'}]});
    final imp = await repo.importFiles(['f1'], 'fo1', exportFormat: 'pdf');
    expect(server.requests.last.body, {'fileIds': ['f1'], 'folderId': 'fo1', 'exportFormat': 'pdf'});
    expect(imp.single.isImport, isTrue);
    expect(imp.single.active, isTrue);

    server.reply('POST $_root/exports', {'items': [{'id': 't2', 'batchId': 'b2', 'direction': 'export', 'status': 'failed', 'name': 'b.docx', 'error': 'Hết dung lượng'}]});
    final exp = await repo.exportDocuments(['doc1']);
    expect(server.requests.last.body, {'documentIds': ['doc1']});
    expect(exp.single.status, GoogleTransferStatus.failed);
    expect(exp.single.error, 'Hết dung lượng');

    server.reply('GET $_root/transfers', {'items': [{'id': 't2', 'batchId': 'b2', 'direction': 'export', 'status': 'done', 'name': 'b.docx'}]});
    expect((await repo.transfers(batchId: 'b2')).single.status, GoogleTransferStatus.done);
    expect(server.requests.last.uri.queryParameters, {'batchId': 'b2'});
    server.reply('POST $_root/transfers/t2/retry', {});
    await repo.retryTransfer('t2');
    server.reply('DELETE $_root/transfers/t2', null, status: 204);
    await repo.dismissTransfer('t2');
    expect(server.requests.last.toString(), 'DELETE $_root/transfers/t2');
  });

  test('lỗi mạng và lỗi máy chủ có thông điệp tiếng Việt', () async {
    server.offline = true;
    try {
      await repo.shortcuts();
      fail('phải ném');
    } on GoogleDriveException catch (e) {
      expect(e.network, isTrue);
      expect(e.message, isNotEmpty);
    }
    server.offline = false;
    server.reply('POST $_root/imports', {'statusCode': 413, 'code': 'GOOGLE_DRIVE_TOO_LARGE', 'message': 'Tệp quá lớn'}, status: 413);
    await expectLater(repo.importFiles(['f'], 'fo'), throwsA(isA<GoogleDriveException>().having((e) => e.tooLarge, 'tooLarge', true)));
  });

  group('link quay về sau OAuth', () {
    test('scheme savinaerp://google-drive?gdrive=ok|error', () {
      expect(GoogleDriveReturn.tryParse('savinaerp://google-drive?gdrive=ok')!.ok, isTrue);
      final bad = GoogleDriveReturn.tryParse('savinaerp://google-drive?gdrive=error&message=Từ%20chối')!;
      expect(bad.ok, isFalse);
      expect(bad.message, 'Từ chối');
      expect(GoogleDriveReturn.tryParse('https://erp.svndts.com/shared?gdrive=ok')!.ok, isTrue);
    });
    test('link khác không bị nhận nhầm', () {
      expect(GoogleDriveReturn.tryParse('savinaerp://chat/c1'), isNull);
      expect(GoogleDriveReturn.tryParse('https://erp.svndts.com/dashboard'), isNull);
      expect(GoogleDriveReturn.tryParse('https://khac.vn/shared?gdrive=ok'), isNull); // đúng host ERP mới nhận
    });
  });
}
