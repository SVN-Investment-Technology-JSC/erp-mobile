import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/features/finance/data/repositories/finance_repository_impl.dart';
import 'package:power_quality_analysis/features/finance/domain/models/finance_models.dart';
import 'package:power_quality_analysis/features/finance/presentation/widgets/reports/finance_report_filters.dart';
import 'package:power_quality_analysis/features/finance/presentation/widgets/reports/finance_select_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

FinanceAccount account(String id, String name) => FinanceAccount.fromJson({'id': id, 'code': id, 'name': name, 'accountType': 'BANK'});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await AppI18n.instance.init();
  });

  test('một tài khoản gửi accountId (máy chủ cũ vẫn hiểu), nhiều tài khoản gửi accountIds, trống không gửi', () {
    final one = <String, dynamic>{};
    financeReportAccountQuery(one, 'a1');
    expect(one, {'accountId': 'a1'});
    final many = <String, dynamic>{};
    financeReportAccountQuery(many, 'a1, a2,a1');
    expect(many, {'accountIds': 'a1,a2'});
    final none = <String, dynamic>{};
    financeReportAccountQuery(none, '');
    financeReportAccountQuery(none, null);
    expect(none, isEmpty);
  });

  test('nhãn ô tài khoản: trống là mọi tài khoản, 1–2 hiện tên, nhiều hơn hiện số lượng', () {
    final accounts = [account('a1', 'Vietcombank'), account('a2', 'Techcombank'), account('a3', 'ACB')];
    expect(financeAccountSelectionLabel(accounts, const []), isNull);
    expect(financeAccountSelectionLabel(accounts, const ['a1', 'a2']), 'Vietcombank, Techcombank');
    expect(financeAccountSelectionLabel(accounts, const ['a1', 'a2', 'a3']), '3 tài khoản');
    expect(financeAccountSelectionLabel(accounts, const ['khong-con']), isNull);
  });

  testWidgets('bảng chọn nhiều tài khoản: tick nhiều mục rồi Áp dụng; chọn đủ thì về mọi tài khoản', (tester) async {
    List<String>? picked;
    const options = [
      FinanceSelectOption(value: 'a1', label: 'Vietcombank'),
      FinanceSelectOption(value: 'a2', label: 'Techcombank'),
      FinanceSelectOption(value: 'a3', label: 'ACB'),
    ];
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => picked = await showFinanceMultiSelectSheet(context,
              title: 'Chọn tài khoản', options: options, selected: const [], allLabel: 'Mọi tài khoản'),
          child: const Text('mở'),
        ),
      ),
    ));
    await tester.tap(find.text('mở'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Vietcombank'));
    await tester.tap(find.text('ACB'));
    await tester.pump();
    await tester.tap(find.text('Áp dụng'));
    await tester.pumpAndSettle();
    expect(picked, ['a1', 'a3']);

    await tester.tap(find.text('mở'));
    await tester.pumpAndSettle();
    for (final name in ['Vietcombank', 'Techcombank', 'ACB']) {
      await tester.tap(find.text(name));
    }
    await tester.pump();
    await tester.tap(find.text('Áp dụng'));
    await tester.pumpAndSettle();
    expect(picked, isEmpty);
  });
}
