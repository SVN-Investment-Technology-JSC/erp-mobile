import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/shared_docs/domain/shared_nas_link.dart';
import 'package:power_quality_analysis/features/shared_docs/domain/shared_nas_logic.dart';
import 'package:power_quality_analysis/features/shared_docs/domain/shared_nas_models.dart';

NasEntry _e(String name, {bool dir = false}) => NasEntry(name: name, path: name, isDir: dir);

void main() {
  test('nasCrumbs tách từng cấp kèm đường dẫn đầy đủ', () {
    expect(nasCrumbs(''), isEmpty);
    final c = nasCrumbs('a/b/c');
    expect(c.map((x) => x.name), ['a', 'b', 'c']);
    expect(c.map((x) => x.path), ['a', 'a/b', 'a/b/c']);
  });

  test('sortNasEntries: thư mục trước, giữ thứ tự trong nhóm', () {
    final r = sortNasEntries([_e('z.pdf'), _e('b', dir: true), _e('a.txt'), _e('a', dir: true)]);
    expect(r.map((e) => e.name), ['b', 'a', 'z.pdf', 'a.txt']);
  });

  test('nasSearchTerm và ngưỡng tìm', () {
    expect(nasSearchTerm('  hợp   đồng  '), 'hợp đồng');
    expect(nasIsSearchable('a'), isFalse);
    expect(nasIsSearchable('ab'), isTrue);
  });

  test('nasIsPreviewable: PDF và ảnh', () {
    expect(nasIsPreviewable('Bản vẽ.PDF'), isTrue);
    expect(nasIsPreviewable('a.jpeg'), isTrue);
    expect(nasIsPreviewable('a.docx'), isFalse);
    expect(nasIsPreviewable('pdf'), isFalse);
  });

  test('nasTypeLabel', () {
    expect(nasTypeLabel(_e('a.XLSX')), 'XLS');
    expect(nasTypeLabel(_e('a.png')), 'IMG');
    expect(nasTypeLabel(_e('noext')), 'TỆP');
  });

  test('nasNameError', () {
    expect(nasNameError('Hợp đồng 2026'), isNull);
    expect(nasNameError('   '), isNotNull);
    expect(nasNameError('..'), isNotNull);
    expect(nasNameError('a/b'), isNotNull);
    expect(nasNameError(r'a\b'), isNotNull);
    expect(nasNameError('a' * 256), isNotNull);
  });

  test('nasBaseNameEnd', () {
    expect(nasBaseNameEnd('bao-cao.pdf', isDir: false), 7);
    expect(nasBaseNameEnd('.env', isDir: false), 4);
    expect(nasBaseNameEnd('thu.muc', isDir: true), 7);
  });

  test('nasUploadSummary', () {
    expect(nasUploadSummary(total: 3, existing: 1, failures: ['x: lỗi']), ['Đã tải lên 1 tệp.', '1 tệp đã có cùng tên trong thư mục, bỏ qua.', '1 tệp lỗi. x: lỗi']);
    expect(nasUploadSummary(total: 0, existing: 0, failures: []), isEmpty);
  });

  group('nasLinkOutcome (mở liên kết Kho NAS)', () {
    const overview = NasOverview(enabled: true, label: 'NAS', account: 'thuyptd', shares: [NasShare('SAVINA', 'DỮ LIỆU CHUNG', 'write')]);

    test('tệp: vào thư mục chứa nó và bôi sáng tệp', () {
      final o = nasLinkOutcome(
        const NasLinkPreview(status: 'ok', share: 'SAVINA', path: 'HỢP ĐỒNG/HĐ 01.pdf', name: 'HĐ 01.pdf', sizeBytes: 9, folderPath: 'HỢP ĐỒNG'),
        overview,
      );
      expect(o.kind, NasLinkOutcomeKind.open);
      expect(o.share?.name, 'SAVINA');
      expect(o.folder, 'HỢP ĐỒNG');
      expect(o.entry?.path, 'HỢP ĐỒNG/HĐ 01.pdf');
      expect(o.entry?.sizeBytes, 9);
    });

    test('thư mục: mở thẳng thư mục, không bôi sáng', () {
      final o = nasLinkOutcome(const NasLinkPreview(status: 'ok', share: 'SAVINA', path: 'HỢP ĐỒNG', name: 'HỢP ĐỒNG', isDir: true, folderPath: 'HỢP ĐỒNG'), overview);
      expect(o.kind, NasLinkOutcomeKind.open);
      expect(o.folder, 'HỢP ĐỒNG');
      expect(o.entry, isNull);
    });

    test('không còn ở vị trí cũ: thư mục cha gần nhất; thư mục chia sẻ không có trong danh sách được vào thì chỉ báo chung', () {
      final o = nasLinkOutcome(const NasLinkPreview(status: 'missing', share: 'SAVINA', nearestFolder: 'HỢP ĐỒNG', message: 'Tệp hoặc thư mục này không còn ở vị trí cũ.'), overview);
      expect(o.kind, NasLinkOutcomeKind.missing);
      expect(o.folder, 'HỢP ĐỒNG');
      expect(o.message, 'Tệp hoặc thư mục này không còn ở vị trí cũ.');
      final other = nasLinkOutcome(const NasLinkPreview(status: 'missing', share: 'LƯƠNG', nearestFolder: ''), overview);
      expect(other.kind, NasLinkOutcomeKind.notice);
      expect(other.message, 'Bạn không có quyền xem mục này.');
    });

    test('không có quyền, Kho NAS tắt, lỗi mạng: một thông báo, không kèm tên', () {
      expect(nasLinkOutcome(const NasLinkPreview(status: 'no_access', message: 'Bạn không có quyền xem mục này.'), overview).message, 'Bạn không có quyền xem mục này.');
      expect(nasLinkOutcome(const NasLinkPreview(status: 'disabled', message: 'Kho NAS chưa được bật cho công ty của bạn.'), overview).kind, NasLinkOutcomeKind.notice);
      expect(nasLinkOutcome(null, overview, failure: 'Mất kết nối.').message, 'Mất kết nối.');
      // Máy chủ trả ok nhưng thư mục chia sẻ không nằm trong danh sách người xem được vào: không mở.
      expect(nasLinkOutcome(const NasLinkPreview(status: 'ok', share: 'LƯƠNG', path: 'a', name: 'a', folderPath: ''), overview).kind, NasLinkOutcomeKind.notice);
    });
  });
}
