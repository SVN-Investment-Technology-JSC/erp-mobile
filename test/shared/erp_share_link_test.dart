import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/shared/utils/erp_share_link.dart';

void main() {
  const base = 'https://erp.svndts.com';

  test('link đơn từ giống web: approvals?request=<mã>, mã được mã hoá', () {
    expect(ErpShareLink.hrmRequest('abc-123', baseUrl: base), 'https://erp.svndts.com/modules/hrm/approvals?request=abc-123');
    expect(ErpShareLink.hrmRequest(' a b&c ', baseUrl: base), 'https://erp.svndts.com/modules/hrm/approvals?request=a+b%26c');
  });

  test('link hồ sơ quy trình giống web: /modules/procedure#workspace/<mã>', () {
    expect(ErpShareLink.procedureInstance('PI-1', baseUrl: base), 'https://erp.svndts.com/modules/procedure#workspace/PI-1');
  });

  test('dấu / thừa ở cuối địa chỉ gốc được bỏ', () {
    expect(ErpShareLink.hrmRequest('1', baseUrl: '$base/'), 'https://erp.svndts.com/modules/hrm/approvals?request=1');
  });
}
