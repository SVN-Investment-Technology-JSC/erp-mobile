import 'package:flutter/material.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../domain/models/finance_models.dart';
import '../utils/finance_format.dart';
import '../utils/finance_scope.dart';
import '../widgets/common/finance_page_guard.dart';
import '../widgets/common/finance_ui.dart';
import '../widgets/settings/finance_settings_panels.dart';

const _k = 'finance.settings';

/// Nhóm cấu hình (web `TABS`). Người chỉ có quyền khoá sổ chỉ thấy "Khoá sổ và duyệt".
enum FinanceSettingsTab {
  receiptReasons('tab_receipt_reasons'),
  paymentReasons('tab_payment_reasons'),
  groups('tab_groups'),
  approval('tab_approval'),
  books('tab_books');

  final String _key;
  const FinanceSettingsTab(this._key);

  String get label => '$_k.$_key'.tr();

  /// Web: `TABS.filter((item) => canManage || item.id === 'books')`.
  static List<FinanceSettingsTab> visibleFor(FinanceCapabilities caps) =>
      caps.canManageSettings ? FinanceSettingsTab.values : const [FinanceSettingsTab.books];
}

/// "Tùy chỉnh" Tài chính (web `settings-screen.tsx`): lý do thu/chi, đối tượng thu chi, quy trình duyệt, khoá sổ và luật duyệt.
class FinanceSettingsScreen extends StatelessWidget {
  const FinanceSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: FinanceColors.bg,
      appBar: financeAppBar(context, '$_k.title'.tr()),
      body: FinancePageGuard(
        page: FinancePage.settings,
        builder: (context, caps) => _FinanceSettingsBody(caps: caps),
      ),
    );
  }
}

class _FinanceSettingsBody extends StatefulWidget {
  final FinanceCapabilities caps;
  const _FinanceSettingsBody({required this.caps});

  @override
  State<_FinanceSettingsBody> createState() => _FinanceSettingsBodyState();
}

class _FinanceSettingsBodyState extends State<_FinanceSettingsBody> {
  final _repo = FinanceScope.instance.repository;
  FinanceSettingsTab _tab = FinanceSettingsTab.receiptReasons;
  FinanceCatalogs? _catalogs;
  FinanceSettings? _settings;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final results = await Future.wait([_repo.getCatalogs(includeInactive: true), _repo.getSettings()]);
      if (!mounted) return;
      setState(() {
        _catalogs = results[0] as FinanceCatalogs;
        _settings = results[1] as FinanceSettings;
        _error = null;
      });
    } catch (e) {
      FinanceScope.instance.onError(e);
      if (!mounted) return;
      setState(() => _error = financeErrorMessage(e, '$_k.load_error'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final tabs = FinanceSettingsTab.visibleFor(widget.caps);
    final tab = tabs.contains(_tab) ? _tab : tabs.first;
    final catalogs = _catalogs;
    final settings = _settings;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          if (tabs.length > 1) ...[
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (var i = 0; i < tabs.length; i++) ...[
                    if (i > 0) const SizedBox(width: 6),
                    FinanceFilterChip(label: tabs[i].label, selected: tab == tabs[i], onTap: () => setState(() => _tab = tabs[i])),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (catalogs == null || settings == null)
            _error != null ? FinanceStateView(error: _error, onRetry: _load) : const FinanceStateView(loading: true)
          else
            _panel(tab, catalogs, settings),
        ],
      ),
    );
  }

  List<FinanceCatalogRow> _reasons(FinanceCatalogs c, FinanceVoucherKind kind) => [
        for (final r in c.reasonsOf(kind))
          FinanceCatalogRow(id: r.id, code: r.code, name: r.name, isActive: r.isActive, requireProject: r.requireProject),
      ];

  Widget _panel(FinanceSettingsTab tab, FinanceCatalogs c, FinanceSettings s) => switch (tab) {
        FinanceSettingsTab.receiptReasons => FinanceCatalogPanel(
            key: const ValueKey('receipt-reasons'),
            title: '$_k.tab_receipt_reasons'.tr(),
            rows: _reasons(c, FinanceVoucherKind.receipt),
            supportsProject: true,
            extra: {'kind': FinanceVoucherKind.receipt.api},
            onSave: (id, body) => _repo.saveReason(id, body),
            onChanged: _load,
          ),
        FinanceSettingsTab.paymentReasons => FinanceCatalogPanel(
            key: const ValueKey('payment-reasons'),
            title: '$_k.tab_payment_reasons'.tr(),
            rows: _reasons(c, FinanceVoucherKind.payment),
            supportsProject: true,
            extra: {'kind': FinanceVoucherKind.payment.api},
            onSave: (id, body) => _repo.saveReason(id, body),
            onChanged: _load,
          ),
        FinanceSettingsTab.groups => FinanceCatalogPanel(
            key: const ValueKey('groups'),
            title: '$_k.tab_groups'.tr(),
            rows: [
              for (final g in c.counterpartyGroups)
                FinanceCatalogRow(id: g.id, code: g.code, name: g.name, isActive: g.isActive),
            ],
            onSave: (id, body) => _repo.saveCounterpartyGroup(id, body),
            onChanged: _load,
          ),
        FinanceSettingsTab.approval => const FinanceApprovalPanel(),
        FinanceSettingsTab.books => FinanceBooksPanel(
            key: ValueKey(s.booksLockedUntil ?? ''),
            settings: s,
            canLock: widget.caps.canLockBooks,
            canManage: widget.caps.canManageSettings,
            onSaved: (next) => setState(() => _settings = next),
          ),
      };
}
