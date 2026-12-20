import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../domain/models/finance_models.dart';
import '../utils/finance_scope.dart';
import '../widgets/common/finance_page_guard.dart';
import '../widgets/common/finance_ui.dart';
import '../widgets/reports/finance_report_analysis_view.dart';
import '../widgets/reports/finance_report_filters.dart';
import '../widgets/reports/finance_report_ledger_view.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Báo cáo thu chi (web `ReportsScreen`): bộ lọc kỳ/tài khoản và hai kiểu báo cáo "Sổ thu chi" / "Phân tích".
class FinanceReportsScreen extends StatefulWidget {
  const FinanceReportsScreen({super.key});

  @override
  State<FinanceReportsScreen> createState() => _FinanceReportsScreenState();
}

class _FinanceReportsScreenState extends State<FinanceReportsScreen> {
  late final List<FinanceReportPreset> _presets = financeReportPresets(financeTodayVn());
  late String _from = _presets.first.from;
  late String _to = _presets.first.to;
  /// Tài khoản lọc (rỗng = mọi tài khoản); nhớ lựa chọn lần cuối như web.
  List<String> _accountIds = const [];
  List<FinanceAccount> _accounts = const [];
  FinanceReportTab _tab = FinanceReportTab.ledger;
  int _refreshKey = 0;

  static const accountsStorageKey = 'finance.report_accounts.v1';

  @override
  void initState() {
    super.initState();
    _restoreAccounts();
    _loadAccounts();
  }

  Future<void> _restoreAccounts() async {
    try {
      final saved = (await SharedPreferences.getInstance()).getStringList(accountsStorageKey) ?? const <String>[];
      if (!mounted || saved.isEmpty) return;
      setState(() => _accountIds = _known(saved));
    } catch (_) {
      // Không đọc được bộ nhớ máy: xem mọi tài khoản.
    }
  }

  /// Bỏ tài khoản đã lưu nhưng nay không còn (đã xoá, mất quyền); chưa tải danh sách thì giữ nguyên.
  List<String> _known(List<String> ids) =>
      _accounts.isEmpty ? ids : [for (final id in ids) if (_accounts.any((a) => a.id == id)) id];

  Future<void> _chooseAccounts(List<String> ids) async {
    setState(() => _accountIds = ids);
    try {
      final prefs = await SharedPreferences.getInstance();
      if (ids.isEmpty) {
        await prefs.remove(accountsStorageKey);
      } else {
        await prefs.setStringList(accountsStorageKey, ids);
      }
    } catch (_) {
      // Không lưu được: vẫn lọc, chỉ không nhớ.
    }
  }

  Future<void> _loadAccounts() async {
    try {
      final items = await FinanceScope.instance.repository.getAccounts();
      if (!mounted) return;
      setState(() {
        _accounts = items;
        _accountIds = _known(_accountIds);
      });
    } catch (e) {
      // Như web: không tải được tài khoản thì ô lọc để trống, báo cáo vẫn chạy.
      FinanceScope.instance.onError(e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: FinanceColors.bg,
      appBar: financeAppBar(
        context,
        'finance.reports.title'.tr(),
        actions: [
          IconButton(
            tooltip: 'common.refresh'.tr(),
            icon: const Icon(LucideIcons.refreshCw),
            onPressed: () => setState(() => _refreshKey++),
          ),
        ],
      ),
      body: FinancePageGuard(
        page: FinancePage.reports,
        builder: (context, caps) {
          final header = FinanceReportFilters(
            presets: _presets,
            from: _from,
            to: _to,
            accountIds: _accountIds,
            accounts: _accounts,
            tab: _tab,
            onPeriodChanged: (from, to) => setState(() {
              _from = from;
              _to = to;
            }),
            onAccountsChanged: _chooseAccounts,
            onTabChanged: (tab) => setState(() => _tab = tab),
          );
          return _tab == FinanceReportTab.ledger
              ? FinanceReportLedgerView(
                  key: const ValueKey('ledger'),
                  from: _from,
                  to: _to,
                  accountId: _accountIds.join(','),
                  refreshKey: _refreshKey,
                  header: header,
                )
              : FinanceReportAnalysisView(
                  key: const ValueKey('analysis'),
                  from: _from,
                  to: _to,
                  accountId: _accountIds.join(','),
                  refreshKey: _refreshKey,
                  header: header,
                );
        },
      ),
    );
  }
}
