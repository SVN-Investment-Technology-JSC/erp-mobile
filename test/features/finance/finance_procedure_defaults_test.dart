// Mặc định điền sẵn khi sửa phiếu sinh từ quy trình (đồng bộ web `procedureVoucherPrefill`).
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/finance/domain/models/finance_models.dart';
import 'package:power_quality_analysis/features/finance/presentation/utils/finance_voucher_rules.dart';

FinanceReason reason(String id, FinanceVoucherKind kind, {bool active = true}) =>
    FinanceReason(id: id, kind: kind, code: id, name: id, isActive: active);

FinanceAccount account(String id, {bool active = true}) => FinanceAccount.fromJson({
      'id': id,
      'code': id,
      'name': id,
      'accountType': 'CASH',
      'isActive': active,
    });

void main() {
  const defaults = FinanceProcedureVoucherDefaults(
    expenseReasonId: 'rc',
    incomeReasonId: 'rt',
    expenseAccountId: 'a1',
    incomeAccountId: 'a2',
  );
  final catalogs = FinanceCatalogs(
    reasons: [reason('rc', FinanceVoucherKind.payment), reason('rt', FinanceVoucherKind.receipt)],
    counterpartyGroups: const [],
  );
  final accounts = [account('a1'), account('a2')];

  ({String? reasonId, String? accountId}) run(
    FinanceVoucherKind kind, {
    String reasonId = '',
    String accountId = '',
    FinanceProcedureVoucherDefaults? d = defaults,
    FinanceCatalogs? c,
    List<FinanceAccount>? a,
  }) =>
      procedureVoucherPrefill(kind,
          currentReasonId: reasonId, currentAccountId: accountId, defaults: d, catalogs: c ?? catalogs, accounts: a ?? accounts);

  test('chưa cấu hình: không điền', () {
    expect(run(FinanceVoucherKind.payment, d: null), (reasonId: null, accountId: null));
    expect(run(FinanceVoucherKind.payment, d: const FinanceProcedureVoucherDefaults()), (reasonId: null, accountId: null));
    expect(FinanceSettings.fromJson(const {}).procedureVoucherDefaults.expenseReasonId, isNull);
  });

  test('phiếu chi lấy mặc định chi, phiếu thu lấy mặc định thu', () {
    expect(run(FinanceVoucherKind.payment), (reasonId: 'rc', accountId: 'a1'));
    expect(run(FinanceVoucherKind.receipt), (reasonId: 'rt', accountId: 'a2'));
  });

  test('không ghi đè ô đã có giá trị', () {
    expect(run(FinanceVoucherKind.payment, reasonId: 'khac', accountId: 'a9'), (reasonId: null, accountId: null));
    expect(run(FinanceVoucherKind.payment, reasonId: 'khac'), (reasonId: null, accountId: 'a1'));
  });

  test('mặc định hết hiệu lực hoặc sai loại thì bỏ qua; chuyển tiền không điền', () {
    final stale = FinanceCatalogs(
      reasons: [reason('rc', FinanceVoucherKind.payment, active: false), reason('rt', FinanceVoucherKind.payment)],
      counterpartyGroups: const [],
    );
    expect(run(FinanceVoucherKind.payment, c: stale, a: [account('a1', active: false)]), (reasonId: null, accountId: null));
    expect(run(FinanceVoucherKind.receipt, c: stale, a: const []), (reasonId: null, accountId: null));
    expect(run(FinanceVoucherKind.transfer), (reasonId: null, accountId: null));
  });

  test('đọc cấu hình từ JSON của máy chủ', () {
    final s = FinanceSettings.fromJson({
      'requireAllocation': true,
      'procedureVoucherDefaults': {'expenseReasonId': 'rc', 'incomeReasonId': null, 'expenseAccountId': 'a1', 'incomeAccountId': ''},
    });
    expect(s.procedureVoucherDefaults.expenseReasonId, 'rc');
    expect(s.procedureVoucherDefaults.incomeReasonId, isNull);
    expect(s.procedureVoucherDefaults.incomeAccountId, isNull);
  });
}
