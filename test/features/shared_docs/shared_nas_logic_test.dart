import 'package:flutter_test/flutter_test.dart';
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
}
