import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/features/inventory/domain/ledger/ledger_models.dart';
import 'package:power_quality_analysis/features/inventory/domain/ledger/purchase_receipt_models.dart';
import 'package:power_quality_analysis/features/inventory/presentation/ledger/purchase_receive_sheet.dart';

const instance = '22222222-2222-4222-8222-222222222222';

PurchaseReceiptOrder order({bool approved = true, List<Map<String, dynamic>>? lines}) => PurchaseReceiptOrder.fromJson({
      'orderCode': 'HS-MUA-1',
      'instanceId': instance,
      'title': 'Đề nghị mua bu lông',
      'procedureStatus': 'running',
      'approvalsComplete': approved,
      'createdAt': '2026-12-13T00:00:00Z',
      'parentCode': 'HS-CHA',
      'status': 'PARTIAL',
      'lines': lines ?? [
        {'materialCode': 'VT-01', 'ordered': 10, 'received': 4, 'remaining': 6, 'unit': 'Cái'},
      ],
      'documents': [
        {'id': 'd1', 'code': 'PN-2026-12-0001', 'status': 'POSTED'},
      ],
    });

final workspace = LedgerWorkspace(
  warehouses: [LedgerWarehouse.fromJson({'id': 'w1', 'code': 'KHO-01', 'name': 'Kho chính'})],
  materials: [
    LedgerMaterial.fromJson({'id': 'm1', 'code': 'VT-01', 'name': 'Bu lông', 'unit': 'Cái', 'trackingMode': 'NONE'}),
    LedgerMaterial.fromJson({'id': 'm2', 'code': 'SR-01', 'name': 'Bơm', 'unit': 'Cái', 'isSerialized': true}),
  ],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await AppI18n.instance.init();
  });

  test('đọc hồ sơ mua: dòng, tổng đã nhận, phiếu đã nhập; vật tư cũ chỉ có cờ serial thì suy ra SERIAL', () {
    final o = order();
    expect(o.approvalsComplete, isTrue);
    expect(o.lines.single.remaining, 6);
    expect(o.receivedTotal, 4);
    expect(o.documentCodes, ['PN-2026-12-0001']);
    expect(workspace.materialByCode('SR-01')?.trackingMode, 'SERIAL');
  });

  test('thân request: bỏ dòng số lượng 0, serial và lô chỉ theo cách theo dõi, có khoá chống lặp', () {
    final lines = [
      PurchaseReceiveDraftLine(materialCode: 'VT-01', materialName: '', unit: 'Cái', remaining: 6, trackingMode: 'NONE', quantity: 6, unitCost: 15000),
      PurchaseReceiveDraftLine(materialCode: 'SR-01', materialName: '', unit: 'Cái', remaining: 2, trackingMode: 'SERIAL', quantity: 2, serialText: 'S1, S2'),
      PurchaseReceiveDraftLine(materialCode: 'LO-01', materialName: '', unit: 'Kg', remaining: 5, trackingMode: 'LOT', quantity: 0),
    ];
    final body = buildReceivePurchaseBody(
      order: order(),
      receiptKey: 'k-1',
      warehouseCode: 'KHO-01',
      documentDate: '2026-12-13',
      supplierName: '  Công ty ABC ',
      invoiceNumber: 'HD-01',
      note: '',
      lines: lines,
    );
    expect(body['instanceId'], instance);
    expect(body['supplierName'], 'Công ty ABC');
    expect(body.containsKey('note'), isFalse);
    expect(body['lines'], [
      {'materialCode': 'VT-01', 'quantity': 6.0, 'unitCost': 15000.0},
      {'materialCode': 'SR-01', 'quantity': 2.0, 'unitCost': 0.0, 'serials': ['S1', 'S2']},
    ]);
    expect(lines[0].over, isFalse);
    lines[0].quantity = 7;
    expect(lines[0].invalid, isTrue);
  });

  testWidgets('sheet: mặc định nhập số còn lại; chưa có nhà cung cấp thì chưa xác nhận được', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: PurchaseReceiveSheet(order: order(), workspace: workspace))));
    await tester.pumpAndSettle();
    expect(find.text('6'), findsWidgets);
    FilledButton submit() => tester.widget<FilledButton>(find.byKey(const Key('purchase_submit')));
    expect(submit().onPressed, isNull);
    await tester.enterText(find.byKey(const Key('purchase_supplier')), 'Công ty ABC');
    await tester.pump();
    expect(submit().onPressed, isNotNull);
    await tester.enterText(find.byKey(const Key('purchase_qty_VT-01')), '7');
    await tester.pump();
    expect(submit().onPressed, isNull);
  });

  testWidgets('sheet: hồ sơ chưa duyệt xong thì báo và không xác nhận được', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: PurchaseReceiveSheet(order: order(approved: false), workspace: workspace))));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('purchase_supplier')), 'Công ty ABC');
    await tester.pump();
    expect(tester.widget<FilledButton>(find.byKey(const Key('purchase_submit'))).onPressed, isNull);
  });
}
