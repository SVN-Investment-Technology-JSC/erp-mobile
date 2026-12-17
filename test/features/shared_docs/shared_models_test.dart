import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/shared_docs/domain/shared_models.dart';

SharedFolder _f(String id, {String? parent, String? access}) => SharedFolder(id: id, name: 'F$id', parentId: parent, access: access);

void main() {
  final folders = [_f('1'), _f('2', parent: '1'), _f('3', parent: '2'), _f('9', parent: 'ẩn')];

  test('childrenOf: gốc gồm cả thư mục có cha không hiện với người xem', () {
    expect(childrenOf(folders, null).map((f) => f.id), ['1', '9']);
    expect(childrenOf(folders, '1').map((f) => f.id), ['2']);
  });

  test('ancestry và branchIds', () {
    expect(ancestry(folders, '3').map((f) => f.id), ['1', '2', '3']);
    expect(branchIds(folders, '1'), {'1', '2', '3'});
    expect(folderLabel(folders, '3'), 'F1 / F2 / F3');
  });

  test('ancestry chặn vòng lặp', () {
    final loop = [_f('a', parent: 'b'), _f('b', parent: 'a')];
    expect(ancestry(loop, 'a').length, 2);
  });

  test('rightsOf: quyền phân hệ là trần, vai trò thư mục quyết định thêm', () {
    const writer = SharedCapabilities(canWriteDocuments: true);
    expect(writer.rightsOf('viewer').write, isFalse);
    expect(writer.rightsOf('editor').write, isTrue);
    expect(writer.rightsOf('editor').remove, isFalse);
    const deleter = SharedCapabilities(canWriteDocuments: true, canDeleteDocuments: true);
    expect(deleter.rightsOf('editor').remove, isTrue);
    const admin = SharedCapabilities(isTenantAdmin: true);
    final r = admin.rightsOf(null);
    expect(r.download && r.remove && r.purge && r.share && r.unlockOthers, isTrue);
    const mgr = SharedCapabilities(canShareFolders: true);
    expect(mgr.rightsOf('manager').share, isTrue);
    expect(mgr.rightsOf('editor').share, isFalse);
  });

  test('expiryTone theo số ngày', () {
    final today = DateTime(2026, 12, 5);
    expect(expiryTone('2026-12-04', today), 'expired');
    expect(expiryTone('2026-12-05', today), 'soon');
    expect(expiryTone('2027-02-03', today), 'soon');
    expect(expiryTone('2027-02-04', today), 'normal');
    expect(expiryTone(null, today), 'normal');
  });

  test('formatBytes, fileBadge, parseTags, nameFromFile', () {
    expect(formatBytes(0), '0 B');
    expect(formatBytes(1536), '1,5 KB');
    expect(formatBytes(2 * 1024 * 1024), '2 MB');
    expect(fileBadge('application/pdf'), 'PDF');
    expect(fileBadge(null, 'a.xlsx'), 'XLS');
    expect(fileBadge('image/png'), 'IMG');
    expect(parseTags('220kV, thí nghiệm, 220KV,'), ['220kV', 'thí nghiệm']);
    expect(nameFromFile('Hợp đồng 01.pdf'), 'Hợp đồng 01');
  });

  test('sharedContentTypeOf đoán theo đuôi khi kiểu không rõ', () {
    expect(sharedContentTypeOf('a.dwg'), 'image/vnd.dwg');
    expect(sharedContentTypeOf('a.pdf', 'application/pdf; charset=x'), 'application/pdf');
    expect(sharedContentTypeOf('a.bin', ''), 'application/octet-stream');
  });

  test('SharedDocument.fromJson đọc phiên bản hiện tại', () {
    final d = SharedDocument.fromJson({
      'id': 'd1',
      'folderId': 'f1',
      'name': 'HĐ',
      'confidentiality': 'restricted',
      'status': 'archived',
      'tags': ['a'],
      'currentVersion': {'id': 'v1', 'versionNo': 2, 'fileName': 'x.pdf', 'contentType': 'application/pdf', 'sizeBytes': 10},
      'versionCount': 2,
      'folderPath': 'A / B',
    });
    expect(d.archived, isTrue);
    expect(d.currentVersion!.versionNo, 2);
    expect(d.currentVersion!.incomplete, isFalse);
  });

  test('sharedFolderIdOfLink đọc mã thư mục từ đường mở của Trợ lý', () {
    expect(sharedFolderIdOfLink('/modules/shared#library/abc-123'), 'abc-123');
    expect(sharedFolderIdOfLink('/modules/shared'), isNull);
    expect(sharedFolderIdOfLink('/modules/shared#library/a%20b'), 'a b');
  });
}
