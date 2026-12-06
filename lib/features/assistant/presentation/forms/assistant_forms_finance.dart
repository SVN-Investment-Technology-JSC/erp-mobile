import 'package:flutter/material.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../../finance/domain/models/finance_models.dart';
import '../../../finance/presentation/screens/finance_voucher_form_screen.dart';
import '../../../finance/presentation/utils/finance_scope.dart';
import '../../../finance/presentation/widgets/voucher_form/voucher_form_data.dart';
import 'assistant_form_registry.dart';

// Form tạo phiếu thu, phiếu chi mà Trợ lý Savina mở với bản nháp (web `assistant-form-screen.tsx`, `assistantPatch`). Form và API
// là của chính phân hệ Tài chính; người dùng xem lại rồi gửi duyệt. Mã lý do, tài khoản, dự án không có trong danh mục và giá
// trị sai kiểu bị bỏ để người dùng tự chọn.

String _text(dynamic v) => v is String ? v.trim() : '';

/// Chuỗi có dấu phân cách ("540.000") không đoán được là bao nhiêu: để trống cho người dùng nhập (web `numberOf`).
double _number(dynamic v) {
  if (v is num) return v < 0 ? 0 : v.toDouble();
  final t = _text(v);
  return RegExp(r'^\d+$').hasMatch(t) ? double.parse(t) : 0;
}

String _date(dynamic v) => RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(_text(v)) ? _text(v) : '';

List<Map<String, dynamic>> _rows(dynamic v) => v is List ? [for (final r in v) if (r is Map) Map<String, dynamic>.from(r)] : const [];

/// Bản nháp (khoá theo `SaveFinanceVoucherRequest`) thành các ô của form (web `assistantPatch`). Ô không điền giữ mặc định.
VoucherFormData assistantVoucherForm(
  Map<String, dynamic> draft, {
  required Set<String> reasonIds,
  required Set<String> accountIds,
  required Set<String> projectIds,
}) {
  final form = VoucherFormData.empty();
  final content = _text(draft['content']);
  if (content.isNotEmpty) form.content = content;
  final date = _date(draft['voucherDate']);
  if (date.isNotEmpty) {
    form.voucherDate = date;
    form.postingDate = date;
  }
  final reason = _text(draft['reasonId']);
  if (reasonIds.contains(reason)) form.reasonId = reason;
  final account = _text(draft['accountId']);
  if (accountIds.contains(account)) form.accountId = account;
  final counterparty = _text(draft['counterpartyName']);
  if (counterparty.isNotEmpty) form.counterpartyName = counterparty;
  final project = _text(draft['allocation']);
  if (projectIds.contains(project)) form.allocProjectId = project;
  final taxRate = _number(draft['taxRate']).clamp(0, 100).toDouble();
  if (taxRate > 0) {
    form.taxIncluded = true;
    form.taxRate = taxRate;
  }
  final lines = _rows(draft['lines']);
  if (lines.isNotEmpty) {
    form.lines = [
      for (final l in lines)
        VoucherLineState(description: _text(l['description']), quantity: _number(l['quantity'] ?? 1), unitAmount: _number(l['unitAmount'])),
    ];
  }
  final invoices = _rows(draft['invoices']);
  if (invoices.isNotEmpty) {
    form.invoices = [
      for (final i in invoices)
        VoucherInvoiceState(invoiceNo: _text(i['invoiceNo']), invoiceDate: _date(i['invoiceDate']), taxCode: _text(i['taxCode']), amount: _number(i['amount'])),
    ];
  }
  return form;
}

Future<AssistantFormResult> _openVoucher(BuildContext context, Map<String, dynamic> draft, FinanceVoucherKind kind) async {
  final caps = await FinanceScope.instance.ensureCapabilities();
  if (caps == null) return AssistantFormResult('unavailable', message: 'finance.assistant.load_failed'.tr());
  if (!caps.of(kind).create) return AssistantFormResult('unavailable', message: 'finance.assistant.no_permission'.tr());
  final repo = FinanceScope.instance.repository;
  FinanceCatalogs catalogs;
  List<FinanceAccount> accounts;
  try {
    catalogs = await repo.getCatalogs();
    accounts = await repo.getAccounts();
  } catch (_) {
    return AssistantFormResult('unavailable', message: 'finance.assistant.load_failed'.tr());
  }
  var projectIds = <String>{};
  try {
    projectIds = (await repo.getWorkspaceProjectOptions()).items.map((p) => p.id).toSet();
  } catch (_) {}
  if (!context.mounted) return AssistantFormResult.cancelled;

  final form = assistantVoucherForm(
    draft,
    reasonIds: {for (final r in catalogs.reasonsOf(kind)) if (r.isActive) r.id},
    accountIds: {for (final a in accounts) if (a.isActive) a.id},
    projectIds: projectIds,
  );
  final saved = await Navigator.of(context).push<FinanceVoucher>(MaterialPageRoute(
    builder: (_) => FinanceVoucherFormScreen(kind: kind, openDetailAfterSave: false, initialForm: form),
  ));
  if (saved == null) return AssistantFormResult.cancelled;
  final path = kind == FinanceVoucherKind.receipt ? 'receipts' : 'payments';
  return AssistantFormResult('saved', id: saved.id, label: saved.code, href: '/modules/finance/$path/${saved.id}');
}

Future<AssistantFormResult> openAssistantReceiptForm(BuildContext context, Map<String, dynamic> draft, String? variant) =>
    _openVoucher(context, draft, FinanceVoucherKind.receipt);

Future<AssistantFormResult> openAssistantPaymentForm(BuildContext context, Map<String, dynamic> draft, String? variant) =>
    _openVoucher(context, draft, FinanceVoucherKind.payment);
