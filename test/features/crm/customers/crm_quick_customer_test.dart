// Nút "+" thêm nhanh khách hàng cạnh ô chọn khách (CRM).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/features/crm/domain/common/crm_directory_models.dart';
import 'package:power_quality_analysis/features/crm/domain/crm_capabilities.dart';
import 'package:power_quality_analysis/features/crm/domain/crm_exception.dart';
import 'package:power_quality_analysis/features/crm/domain/customers/crm_customer_models.dart';
import 'package:power_quality_analysis/features/crm/presentation/common/crm_pickers.dart';
import 'package:power_quality_analysis/features/crm/presentation/customers/sheets/crm_quick_customer_sheet.dart';
import 'package:power_quality_analysis/features/crm/presentation/utils/crm_scope.dart';

CrmStatus _status({required bool canWrite}) => CrmStatus(
  tenantId: 't',
  userId: 'u',
  schemaExists: true,
  tablesReady: true,
  capabilities: CrmCapabilities(canWriteOpportunity: canWrite),
  inventoryEntitled: false,
  canAccessInventory: false,
);

CrmCustomerDetail _detail(String id, String code, String name) =>
    CrmCustomerDetail.fromJson({'id': id, 'code': code, 'name': name, 'version': 1});

const _addKey = ValueKey('crm-quick-add-customer');

void main() {
  tearDown(() => CrmScope.instance.status.value = null);

  Widget host(Widget child) => MaterialApp(
    home: Scaffold(body: Padding(padding: const EdgeInsets.all(16), child: child)),
  );

  group('hiện/ẩn theo quyền', () {
    testWidgets('không có quyền thêm khách thì ẩn nút +', (tester) async {
      CrmScope.instance.status.value = _status(canWrite: false);
      await tester.pumpWidget(host(CrmCustomerSelectField(value: null, onChanged: (_) {})));
      expect(find.byKey(_addKey), findsNothing);
    });

    testWidgets('chưa tải quyền thì ẩn nút +', (tester) async {
      await tester.pumpWidget(host(CrmCustomerSelectField(value: null, onChanged: (_) {})));
      expect(find.byKey(_addKey), findsNothing);
    });

    testWidgets('có quyền thì hiện nút +, tắt khi quickAdd=false hoặc ô bị khoá', (tester) async {
      CrmScope.instance.status.value = _status(canWrite: true);
      await tester.pumpWidget(host(CrmCustomerSelectField(value: null, onChanged: (_) {})));
      expect(find.byKey(_addKey), findsOneWidget);

      await tester.pumpWidget(host(CrmCustomerSelectField(value: null, quickAdd: false, onChanged: (_) {})));
      expect(find.byKey(_addKey), findsNothing);

      await tester.pumpWidget(host(CrmCustomerSelectField(value: null, enabled: false, onChanged: (_) {})));
      expect(find.byKey(_addKey), findsNothing);
    });

    testWidgets('quản trị tenant luôn thấy nút +', (tester) async {
      CrmScope.instance.status.value = CrmStatus(
        tenantId: 't',
        userId: 'u',
        schemaExists: true,
        tablesReady: true,
        capabilities: const CrmCapabilities(isTenantAdmin: true),
        inventoryEntitled: false,
        canAccessInventory: false,
      );
      await tester.pumpWidget(host(CrmQuickAddCustomerButton(onCreated: (_) {})));
      expect(find.byKey(_addKey), findsOneWidget);
    });
  });

  group('thêm nhanh', () {
    Future<void> open(WidgetTester tester, CrmCreateCustomer create, List<CrmCustomerSummary> created) async {
      CrmScope.instance.status.value = _status(canWrite: true);
      await tester.pumpWidget(host(CrmQuickAddCustomerButton(create: create, onCreated: created.add)));
      await tester.tap(find.byKey(_addKey));
      await tester.pumpAndSettle();
    }

    testWidgets('lưu xong đóng sheet và trả khách vừa tạo để tự chọn', (tester) async {
      final bodies = <Map<String, dynamic>>[];
      final created = <CrmCustomerSummary>[];
      await open(tester, (body) async {
        bodies.add(body);
        return _detail('c-new', 'KH0001', 'Công ty A');
      }, created);

      await tester.enterText(find.byKey(const ValueKey('crm-quick-customer-name')), '  Công ty A ');
      await tester.enterText(find.byKey(const ValueKey('crm-quick-customer-phone')), '0901234567');
      await tester.tap(find.text('crm.common.save'.tr()));
      await tester.pumpAndSettle();

      expect(created.single.id, 'c-new');
      expect(created.single.name, 'Công ty A');
      expect(bodies.single['name'], 'Công ty A');
      expect(bodies.single['phone'], '0901234567');
      expect(bodies.single['taxCode'], isNull);
      expect(bodies.single['confirmDuplicateTaxCode'], false);
      expect(find.byKey(const ValueKey('crm-quick-customer-name')), findsNothing, reason: 'sheet đã đóng');
    });

    testWidgets('thiếu tên hoặc MST sai thì không gọi máy chủ', (tester) async {
      var calls = 0;
      final created = <CrmCustomerSummary>[];
      await open(tester, (body) async {
        calls++;
        return _detail('x', 'x', 'x');
      }, created);

      await tester.tap(find.text('crm.common.save'.tr()));
      await tester.pumpAndSettle();
      expect(find.text('crm.customers.form.name_required'.tr()), findsOneWidget);

      await tester.enterText(find.byKey(const ValueKey('crm-quick-customer-name')), 'A');
      await tester.enterText(find.byKey(const ValueKey('crm-quick-customer-tax')), '123');
      await tester.tap(find.text('crm.common.save'.tr()));
      await tester.pumpAndSettle();
      expect(find.text('crm.customers.form.tax_code_invalid'.tr()), findsOneWidget);
      expect(calls, 0);
      expect(created, isEmpty);
    });

    CrmException duplicate() => const CrmException(
      statusCode: 409,
      code: kCrmDuplicateTaxCode,
      message: 'trùng',
      data: {
        'matches': [
          {'id': 'c-old', 'code': 'KH0007', 'name': 'Công ty Cũ'},
        ],
      },
    );

    testWidgets('trùng MST: báo gọn, gợi ý chọn khách đã có', (tester) async {
      final created = <CrmCustomerSummary>[];
      await open(tester, (body) async => throw duplicate(), created);

      await tester.enterText(find.byKey(const ValueKey('crm-quick-customer-name')), 'Công ty Mới');
      await tester.enterText(find.byKey(const ValueKey('crm-quick-customer-tax')), '0101234567');
      await tester.tap(find.text('crm.common.save'.tr()));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('crm-quick-customer-duplicate')), findsOneWidget);
      expect(find.text('KH0007 - Công ty Cũ'), findsOneWidget);
      expect(find.text('crm.customers.quick.create_anyway'.tr()), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('crm-quick-customer-use-c-old')));
      await tester.pumpAndSettle();
      expect(created.single.id, 'c-old');
      expect(created.single.name, 'Công ty Cũ');
    });

    testWidgets('trùng MST: "Vẫn tạo mới" gửi lại kèm xác nhận', (tester) async {
      final bodies = <Map<String, dynamic>>[];
      final created = <CrmCustomerSummary>[];
      await open(tester, (body) async {
        bodies.add(body);
        if (body['confirmDuplicateTaxCode'] != true) throw duplicate();
        return _detail('c-new', 'KH0008', 'Công ty Mới');
      }, created);

      await tester.enterText(find.byKey(const ValueKey('crm-quick-customer-name')), 'Công ty Mới');
      await tester.enterText(find.byKey(const ValueKey('crm-quick-customer-tax')), '0101234567');
      await tester.tap(find.text('crm.common.save'.tr()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('crm.customers.quick.create_anyway'.tr()));
      await tester.pumpAndSettle();

      expect(bodies.map((b) => b['confirmDuplicateTaxCode']), [false, true]);
      expect(created.single.id, 'c-new');
    });

    testWidgets('lỗi khác: giữ sheet và dữ liệu đã nhập, báo lỗi', (tester) async {
      final created = <CrmCustomerSummary>[];
      await open(tester, (body) async => throw const CrmException(statusCode: 500, message: 'Máy chủ lỗi'), created);

      await tester.enterText(find.byKey(const ValueKey('crm-quick-customer-name')), 'Công ty A');
      await tester.tap(find.text('crm.common.save'.tr()));
      await tester.pumpAndSettle();

      expect(created, isEmpty);
      expect(find.text('Công ty A'), findsOneWidget);
      expect(find.textContaining('Máy chủ lỗi'), findsOneWidget);
    });
  });
}
