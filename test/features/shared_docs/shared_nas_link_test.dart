import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/shared_docs/domain/shared_nas_link.dart';

const _origin = 'https://erp.example.vn';
const _hosts = {'erp.example.vn'};

void main() {
  test('dựng liên kết đọc được: chữ có dấu, dấu cách, ngoặc được mã hoá; "/" giữa các đoạn giữ nguyên; đọc lại ra đúng mục', () {
    const t = NasLinkTarget('SAVINA', '01. HỢP ĐỒNG 2025/HĐ (bản 1) & #2+.pdf');
    final link = buildNasLink(_origin, t);
    expect(
      link,
      '$_origin/modules/shared/nas?share=SAVINA&path=01.%20H%E1%BB%A2P%20%C4%90%E1%BB%92NG%202025/H%C4%90%20%28b%E1%BA%A3n%201%29%20%26%20%232%2B.pdf',
    );
    expect(RegExp(r"[()'!*\s]").hasMatch(link), isFalse);
    expect(parseNasLink(link, hosts: _hosts), t);
  });

  test('gốc thư mục chia sẻ không có path; tên thư mục chia sẻ có dấu cách', () {
    final link = buildNasLink('$_origin/', const NasLinkTarget('PHÒNG OM', ''));
    expect(link, '$_origin/modules/shared/nas?share=PH%C3%92NG%20OM');
    expect(parseNasLink(link, hosts: _hosts), const NasLinkTarget('PHÒNG OM', ''));
  });

  test('chỉ nhận đúng host ERP, đúng đường dẫn; nhận đường dẫn tương đối, "/" cuối, mã hoá cũ', () {
    final rel = nasLinkPath(const NasLinkTarget('KINH DOANH', 'A/B'));
    expect(parseNasLink(rel, hosts: _hosts), const NasLinkTarget('KINH DOANH', 'A/B'));
    expect(parseNasLink('$_origin/modules/shared/nas/?share=X&path=a%2Fb%2F', hosts: _hosts), const NasLinkTarget('X', 'a/b'));
    for (final bad in [
      'https://khac.example.vn$rel',
      '$_origin/modules/shared?share=X',
      '$_origin/modules/shared/nasx?share=X',
      '$_origin/modules/shared/nas',
      'ftp://erp.example.vn/modules/shared/nas?share=X',
      'javascript:alert(1)',
      '//erp.example.vn/modules/shared/nas?share=X',
      'modules/shared/nas?share=X',
    ]) {
      expect(parseNasLink(bad, hosts: _hosts), isNull, reason: bad);
    }
  });

  test('chặn path traversal, "\\", ký tự điều khiển, mã hoá hỏng, quá dài', () {
    for (final path in ['../KINH DOANH', 'a/../b', 'a/./b', 'a%5Cb', 'a%00b', 'a%0Ab', '%E0%A4%A']) {
      expect(parseNasLink('$_origin/modules/shared/nas?share=SAVINA&path=$path', hosts: _hosts), isNull, reason: path);
    }
    expect(parseNasLink('$_origin/modules/shared/nas?share=..', hosts: _hosts), isNull);
    expect(parseNasLink('$_origin/modules/shared/nas?share=a%2Fb', hosts: _hosts), isNull);
    expect(parseNasLink('$_origin/modules/shared/nas?share=${'x' * 256}', hosts: _hosts), isNull);
    expect(parseNasLink('$_origin/modules/shared/nas?share=S&path=${'a/' * 2100}', hosts: _hosts), isNull);
    expect(() => nasLinkPath(const NasLinkTarget('S', '../x')), throwsArgumentError);
    expect(() => nasLinkPath(const NasLinkTarget('a/b', '')), throwsArgumentError);
  });

  test('dòng đường dẫn rút gọn và thư mục cha', () {
    expect(nasLinkParent('A/B/c.pdf'), 'A/B');
    expect(nasLinkParent('c.pdf'), '');
    expect(nasLinkTrail('SAVINA', '01. HỢP ĐỒNG 2025'), 'SAVINA › 01. HỢP ĐỒNG 2025');
    expect(nasLinkTrail('SAVINA', ''), 'SAVINA');
    expect(nasLinkTrail('SAVINA', 'A/B/C/D'), 'SAVINA › … › C › D');
  });

  test('NasLinkPreview đọc kết quả máy chủ; thiếu trường thì mặc định an toàn', () {
    final ok = NasLinkPreview.fromJson({'status': 'ok', 'shareLabel': 'SAVINA', 'name': 'a.pdf', 'isDir': false, 'sizeBytes': 12, 'folderPath': 'A', 'path': 'A/a.pdf'});
    expect(ok.ok, isTrue);
    expect(ok.sizeBytes, 12);
    final denied = NasLinkPreview.fromJson({'status': 'no_access', 'message': 'Bạn không có quyền xem mục này.'});
    expect(denied.ok, isFalse);
    expect(denied.name, isNull);
    expect(NasLinkPreview.fromJson(const {}).status, 'unavailable');
  });
}
