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
  });
}
