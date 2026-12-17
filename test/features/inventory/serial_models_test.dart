import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/inventory/domain/serials/serial_models.dart';

SerialItem _s(String serial, {String? code, String? state, String quality = 'PASSED'}) => SerialItem(
      id: serial,
      materialId: 'm',
      materialCode: code,
      serialNumber: serial,
      currentStatus: 'OPERATING',
      locationType: '',
      qualityStatus: quality,
      stockState: state,
    );

void main() {
  test('parseSerialInput tách theo dòng, dấu phẩy, chấm phẩy và bỏ trùng', () {
    expect(parseSerialInput('A1\nA2, A3;A1 \n\n'), ['A1', 'A2', 'A3']);
  });

  test('foldVietnamese bỏ dấu', () {
    expect(foldVietnamese('Đồng hồ Điện'), 'dong ho dien');
  });

  test('filterSerials lọc theo vật tư, vị trí sổ kho và ô tìm', () {
    final rows = [
      _s('SN1', code: 'RLY', state: 'IN_STOCK'),
      _s('SN2', code: 'RLY'),
      _s('XY9', code: 'CBL', state: 'ISSUED'),
    ];
    expect(filterSerials(rows, materialCode: 'RLY').length, 2);
    expect(filterSerials(rows, stockState: kSerialNotInLedger).map((e) => e.serialNumber), ['SN2']);
    expect(filterSerials(rows, stockState: 'ISSUED').map((e) => e.serialNumber), ['XY9']);
    expect(filterSerials(rows, query: 'rơ le', materialNameByCode: {'RLY': 'Rơ-le bảo vệ'}).length, 0);
    expect(filterSerials(rows, query: 'bao ve', materialNameByCode: {'RLY': 'Rơ-le bảo vệ'}).length, 2);
  });

  test('SerialItem.locked khi đã vào sổ kho hoặc gắn tài sản', () {
    expect(_s('a', state: 'IN_STOCK').locked, isTrue);
    expect(_s('a').locked, isFalse);
  });

  test('SerialHistoryData.fromJson đọc vòng đời', () {
    final h = SerialHistoryData.fromJson({
      'serialNumber': 'SN1',
      'materialCode': 'RLY',
      'materialName': 'Rơ-le',
      'qualityStatus': 'QUARANTINE',
      'lastIssue': {'documentCode': 'PX01', 'issuedAt': '2026-12-01T00:00:00Z'},
      'movements': [
        {'id': '1', 'movementType': 'RECEIPT', 'qualityStatus': 'PASSED', 'occurredAt': '2026-11-01T00:00:00Z'},
      ],
    });
    expect(h.lastIssueCode, 'PX01');
    expect(h.movements.single.movementType, 'RECEIPT');
  });
}
