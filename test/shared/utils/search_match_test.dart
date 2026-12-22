import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/shared/utils/search_match.dart';

void main() {
  group('tìm dạng %text% (chứa chữ, không chỉ đầu chuỗi)', () {
    test('khớp ở giữa và cuối tên, không chỉ ở đầu', () {
      expect(matchesSearch('phu my', ['DT001', 'Dự án điện mặt trời Phù Mỹ']), isTrue);
      expect(matchesSearch('mặt trời', ['Dự án điện mặt trời']), isTrue);
      expect(matchesSearch('001', ['DA-2026-001', 'Nhà máy']), isTrue);
    });

    test('không phân biệt hoa thường và dấu', () {
      expect(matchesSearch('DU AN', ['Dự án A']), isTrue);
      expect(matchesSearch('đơn công tác', ['Don cong tac']), isTrue);
    });

    test('nhiều từ: đủ mọi từ, thứ tự tuỳ ý', () {
      expect(matchesSearch('phù mỹ dự án', ['Dự án EVN Phù Mỹ']), isTrue);
      expect(matchesSearch('phù mỹ kho', ['Dự án EVN Phù Mỹ']), isFalse);
    });

    test('ô tìm trống hoặc toàn dấu cách thì khớp tất cả; trường rỗng/null không gây lỗi', () {
      expect(matchesSearch('', ['x']), isTrue);
      expect(matchesSearch('   ', const [null, '']), isTrue);
      expect(matchesSearch('a', const [null, '']), isFalse);
    });

    test('chữ gõ dạng tổ hợp (NFD) cũng bỏ dấu', () {
      expect(foldSearchText('Hồng'), 'hong');
      expect(matchesSearch('hong', ['Hồng Phong']), isTrue);
    });
  });

  // Port y hệt spec web `contracts-workspace/src/lib/search-match.spec.ts`.
  group('luật khớp chung của ô tìm Dự án / Công việc', () {
    CompiledSearch q(String text) => compileSearch(text)!;

    test('chữ trống thì không tìm', () {
      expect(compileSearch('   '), isNull);
      expect(compileSearch(null), isNull);
      expect(compileSearch(' - , . '), isNull);
    });

    test('mỗi từ khớp ĐẦU một từ: "hong" không khớp "phòng", "không"', () {
      expect(searchMatches(q('hong phong'), const [SearchField('Phòng Kinh doanh không dùng')]), isFalse);
      expect(searchMatches(q('hong phong'), const [SearchField('Nhà máy Hồng Phong')]), isTrue);
      expect(searchMatches(q('phon'), const [SearchField('Hồng Phong')]), isTrue);
    });

    test('gõ có dấu thì so dấu, không dấu thì bỏ qua dấu', () {
      expect(searchMatches(q('hồng'), const [SearchField('Kho hông sau')]), isFalse);
      expect(searchMatches(q('hong'), const [SearchField('Kho hông sau')]), isTrue);
      expect(searchMatches(q('HỒNG'), const [SearchField('hồng phong')]), isTrue);
      expect(searchMatches(q('dich vu'), const [SearchField('Dịch vụ kỹ thuật')]), isTrue);
      expect(searchMatches(q('đức'), const [SearchField('Nguyễn Văn Đức')]), isTrue);
      expect(searchMatches(q('duc'), const [SearchField('Nguyễn Văn Đức')]), isTrue);
    });

    test('trường mã khớp bất kỳ đoạn nào; đủ mọi từ ở bất kỳ trường nào', () {
      expect(searchMatches(q('024'), const [SearchField('DA-2024-01', substring: true)]), isTrue);
      expect(searchMatches(q('024'), const [SearchField('DA-2024-01')]), isFalse);
      expect(searchMatches(q('tan an dien'), const [SearchField('Nhà máy Tân An'), SearchField('Điện mặt trời')]), isTrue);
      expect(searchMatches(q('tan an gio'), const [SearchField('Nhà máy Tân An'), SearchField('Điện mặt trời')]), isFalse);
    });

    test('xếp hạng: cụm liền nhau ở trường chính > cụm ở trường khác > rải rác; trùng hẳn tên cao nhất', () {
      final search = q('hồng phong');
      final exact = searchScore(search, const [SearchField('Hồng Phong', primary: true)]);
      final inName = searchScore(search, const [SearchField('Nhà máy Hồng Phong', primary: true)]);
      final inDesc = searchScore(search, const [SearchField('Bảo trì', primary: true), SearchField('Trạm Hồng Phong')]);
      final scattered = searchScore(search, const [SearchField('Hồng Lĩnh', primary: true), SearchField('Phòng Kỹ thuật')]);
      expect(scattered, greaterThan(0));
      expect(exact, greaterThan(inName));
      expect(inName, greaterThan(inDesc));
      expect(inDesc, greaterThan(scattered));
      // Điểm đúng như web: nền 1, cụm ở trường chính +300, đủ từ trong trường chính +50, trùng hẳn +100; cụm ở trường khác +200.
      expect(exact, 451);
      expect(inName, 351);
      expect(inDesc, 201);
      expect(scattered, 1);
      expect(searchScore(search, const [SearchField('Phòng Kinh doanh không dùng', primary: true)]), 0);
    });
  });

  group('chuẩn hoá chữ tiếng Việt (thay normalize NFC của web)', () {
    test('chữ gõ dạng tổ hợp được dựng lại thành chữ dựng sẵn, mọi thứ tự dấu', () {
      expect(lowerAccented('Hồng'), 'hồng');
      expect(lowerAccented('Ận'), 'ận');
      expect(lowerAccented('ận'), 'ận');
      expect(lowerAccented('ứ'), 'ứ');
      expect(lowerAccented('ồ'), 'ồ');
      expect(lowerAccented('ĐỨC Phòng'), 'đức phòng');
      // Chữ không phải tiếng Việt giữ nguyên dấu tổ hợp.
      expect(lowerAccented('ñ'), 'ñ');
    });

    test('chữ tìm và dữ liệu gõ tổ hợp vẫn so dấu đúng', () {
      expect(searchMatches(compileSearch('hồng')!, const [SearchField('Nhà máy Hồng Phong')]), isTrue);
      expect(searchMatches(compileSearch('hồng')!, const [SearchField('Nhà máy Hồng Phong')]), isTrue);
      expect(searchMatches(compileSearch('hồng')!, const [SearchField('Kho hông sau')]), isFalse);
    });

    test('tách từ theo ký tự không phải chữ/số: "hồng-phong" là hai từ', () {
      final search = compileSearch('Hồng-Phong, 2024')!;
      expect(search.terms.map((t) => t.raw), ['hồng', 'phong', '2024']);
      expect(search.terms.map((t) => t.accented), [true, false, false]);
      expect(search.terms.first.folded, 'hong');
    });
  });

  group('rankBySearch: lọc + xếp điểm giảm dần, cùng điểm giữ thứ tự cũ', () {
    List<SearchField> fields(String name) => [SearchField(name, primary: true)];

    test('không tìm thì trả nguyên danh sách', () {
      expect(rankBySearch(['b', 'a'], compileSearch('  '), fields), ['b', 'a']);
    });

    test('bỏ mục không khớp, liên quan nhất lên đầu, cùng điểm giữ thứ tự', () {
      final names = [
        'Phòng Kinh doanh không dùng',
        'Hồng Lĩnh - Trạm Phong Điền',
        'Nhà máy Hồng Phong',
        'Hồng Phong',
        'Kho Hồng Phong B',
      ];
      expect(rankBySearch(names, compileSearch('hong phong'), fields), [
        'Hồng Phong',
        'Nhà máy Hồng Phong',
        'Kho Hồng Phong B',
        'Hồng Lĩnh - Trạm Phong Điền',
      ]);
    });
  });
}
