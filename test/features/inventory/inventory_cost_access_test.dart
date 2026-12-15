import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/inventory/domain/inventory_capabilities.dart';
import 'package:power_quality_analysis/features/inventory/presentation/reports/inventory_report_export.dart';
import 'package:power_quality_analysis/features/inventory/presentation/utils/inventory_scope.dart';

void main() {
  group('InventoryCapabilities: quyền giá vốn do server trả', () {
    test('đọc cờ xem và sửa giá vốn từ /capabilities', () {
      final reader = InventoryCapabilities.fromJson({'canManage': false, 'canReadCost': true, 'canWriteCost': false});
      expect(reader.canReadCost, isTrue);
      expect(reader.canWriteCost, isFalse);
      final none = InventoryCapabilities.fromJson({'canManage': true, 'canReadCost': false, 'canWriteCost': false});
      expect(none.canReadCost, isFalse);
      expect(none.canWriteCost, isFalse);
    });

    test('server cũ chưa trả cờ: hiện giá vốn như trước, quyền sửa theo quyền quản lý', () {
      final old = InventoryCapabilities.fromJson({'canManage': true});
      expect(old.canReadCost, isTrue);
      expect(old.canWriteCost, isTrue);
      expect(InventoryCapabilities.fromJson({'canManage': false}).canWriteCost, isFalse);
    });

    test('chưa tải xong quyền (none): ẩn giá vốn', () {
      expect(InventoryCapabilities.none.canReadCost, isFalse);
      expect(InventoryCapabilities.none.canWriteCost, isFalse);
    });
  });

  group('xuất báo cáo kho', () {
    test('bỏ các cột giá vốn, giá trị theo nhãn cột, giữ nguyên số lượng', () {
      InventoryScope.instance.capabilities.value = const InventoryCapabilities(canReadCost: false);
      addTearDown(InventoryScope.instance.reset);
      // Trong test chưa nạp bản dịch nên nhãn cột chính là khoá i18n (cùng cách `shareReportSheets` đối chiếu).
      const key = 'inventory.reports.col';
      final sheet = ReportSheet(
        name: 'Tồn',
        intro: const ['Tồn kho'],
        headers: const ['Mã', 'Số lượng', '$key.avg_cost', '$key.stock_value', '$key.value_in'],
        rows: const [
          ['A', 5, 100, 500, 7],
        ],
      );
      final result = withoutCostColumns(sheet);
      expect(result.headers, ['Mã', 'Số lượng']);
      expect(result.rows.single, ['A', 5]);
      // Trang tính không có cột giá vốn thì giữ nguyên (cùng đối tượng).
      expect(identical(withoutCostColumns(result), result), isTrue);
    });
  });
}
