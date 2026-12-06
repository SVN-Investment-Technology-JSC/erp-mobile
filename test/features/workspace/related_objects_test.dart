import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/workspace/domain/models/related_object_models.dart';

void main() {
  group('RelatedObjectLogic', () {
    test('nhãn hiển thị mã — tên, không lặp mã', () {
      expect(RelatedObjectLogic.displayLabel('BG-01', 'Báo giá máy phát'), 'BG-01 — Báo giá máy phát');
      expect(RelatedObjectLogic.displayLabel('BG-01', 'bg-01 Báo giá'), 'bg-01 Báo giá');
      expect(RelatedObjectLogic.displayLabel(null, 'Hợp đồng'), 'Hợp đồng');
      expect(RelatedObjectLogic.displayLabel('HD-9', ''), 'HD-9');
    });

    test('chỉ mở đường dẫn nội bộ; hồ sơ không xem được thì không mở', () {
      expect(RelatedObjectLogic.safeLaunchUrl('/modules/crm#quotes/1'), '/modules/crm#quotes/1');
      expect(RelatedObjectLogic.safeLaunchUrl('//evil.example/x'), isNull);
      expect(RelatedObjectLogic.safeLaunchUrl('javascript:alert(1)'), isNull);
      expect(RelatedObjectLogic.safeLaunchUrl('https://other.example'), isNull);
      const forbidden = RelatedObject(id: 'r', kind: 'crm.quote', label: 'x', launchUrl: '/modules/crm', unavailableReason: 'forbidden');
      const unreachable = RelatedObject(id: 'r', kind: 'crm.quote', label: 'x', launchUrl: '/modules/crm', unavailableReason: 'unreachable');
      expect(RelatedObjectLogic.launchHref(forbidden), isNull);
      expect(RelatedObjectLogic.launchHref(unreachable), '/modules/crm');
    });

    test('định dạng giá trị: tiền, ngày, trống', () {
      expect(RelatedObjectLogic.formatFieldValue(const RelatedObjectField(key: 'v', label: 'Giá trị', value: 1200000, type: 'money')),
          '1.200.000 ₫');
      expect(RelatedObjectLogic.formatFieldValue(const RelatedObjectField(key: 'd', label: 'Ngày', value: '2026-12-05', type: 'date')),
          '05/12/2026');
      expect(RelatedObjectLogic.formatFieldValue(const RelatedObjectField(key: 't', label: 'Ghi chú', value: '  ')), '—');
    });

    test('nhóm theo loại, xếp theo tên nhóm; nơi gắn', () {
      final list = RelatedObjectList.fromJson({
        'canAdd': true,
        'items': [
          {'id': '1', 'kind': 'crm.quote', 'kindLabel': 'Báo giá', 'label': 'A', 'entityType': 'project', 'canRemove': true},
          {'id': '2', 'kind': 'crm.contract', 'kindLabel': 'Hợp đồng', 'label': 'B', 'entityType': 'work_item', 'entityId': 'w1'},
          {'id': '3', 'kind': 'crm.quote', 'kindLabel': 'Báo giá', 'label': 'C', 'entityType': 'work_item', 'entityId': 'w2', 'entityLabel': 'CV002 · Lắp đặt'},
        ],
      });
      expect(list.canAdd, isTrue);
      final groups = RelatedObjectLogic.group(list.items);
      expect(groups.map((g) => g.label).toList(), ['Báo giá', 'Hợp đồng']);
      expect(groups.first.items.length, 2);
      String? label(String id) => id == 'w1' ? 'CV001 · Khảo sát' : null;
      expect(RelatedObjectLogic.attachedToLabel(list.items[0], label), 'Dự án');
      expect(RelatedObjectLogic.attachedToLabel(list.items[1], label), 'CV001 · Khảo sát');
      expect(RelatedObjectLogic.attachedToLabel(list.items[2], label), 'CV002 · Lắp đặt');
      expect(list.items[0].canRemove, isTrue);
      expect(list.items[1].canRemove, isFalse);
    });
  });
}
