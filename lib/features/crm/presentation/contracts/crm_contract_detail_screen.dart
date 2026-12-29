import 'package:flutter/material.dart';
import '../../../../shared/widgets/related_projects_card.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../data/contracts/contracts_repository.dart';
import '../../domain/contracts/crm_contract_models.dart';
import '../../domain/crm_capabilities.dart';
import '../common/crm_dialogs.dart';
import '../common/crm_object_approval_card.dart';
import '../common/crm_format.dart';
import '../common/crm_material_picker.dart';
import '../common/crm_page_guard.dart';
import '../common/crm_state_views.dart';
import '../common/crm_ui.dart';
import '../crm_nav.dart';
import '../crm_routes.dart';
import '../documents/crm_documents_panel.dart';
import '../utils/crm_scope.dart';
import 'crm_contract_form_sheet.dart';
import 'crm_contract_terms.dart';
import 'crm_fulfillment_ui.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Chi tiết hợp đồng (web `contracts/contract-detail.tsx`, T4-15): thông tin, dòng giá khung (kho giữ hàng từng
/// dòng), lưới đợt thanh toán (tổng phải bằng 100% giá trị), đơn bán gắn hợp đồng, tài liệu, nhật ký; xác nhận (giữ
/// hàng ở Kho), huỷ, hoàn thành, thanh lý.
class CrmContractDetailScreen extends StatefulWidget {
  final String contractId;
  const CrmContractDetailScreen({super.key, required this.contractId});

  /// Màn đã dựng xong (chỉ để theo dõi; màn chi tiết không có ô Trang chủ).
  static const bool ready = true;

  @override
  State<CrmContractDetailScreen> createState() => _CrmContractDetailScreenState();
}

class _CrmContractDetailScreenState extends State<CrmContractDetailScreen> {
  final ContractsRepository _repo = ContractsRepository.instance;
  CrmContractDetail? _detail;
  String? _error;
  bool _busy = false;
  List<CrmTermDraft> _terms = [];
  String _termsBaseline = '';

  @override
  void dispose() {
    for (final t in _terms) {
      t.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final next = await _repo.getContract(widget.contractId);
      if (!mounted) return;
      _apply(next);
      setState(() => _error = null);
    } catch (e) {
      CrmScope.instance.onError(e);
      if (!mounted) return;
      setState(() => _error = crmErrorMessage(e, 'crm.contracts.load_failed'));
    }
  }

  /// Nhận bản mới của hợp đồng: đặt lại lưới đợt thanh toán (web `setDetail` + `setTerms`).
  void _apply(CrmContractDetail next) {
    _disposeLater(_terms);
    _terms = next.paymentTerms.map(CrmTermDraft.fromTerm).toList();
    _termsBaseline = _signature(_terms);
    setState(() => _detail = next);
  }

  /// Bỏ controller của lưới cũ sau khung hình kế (ô nhập còn gắn controller tới lúc dựng lại).
  void _disposeLater(List<CrmTermDraft> old) {
    if (old.isEmpty) return;
    final copy = List<CrmTermDraft>.of(old);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final t in copy) {
        t.dispose();
      }
    });
  }

  String _signature(List<CrmTermDraft> terms) => terms.map((t) => t.signature).join('\u0002');

  bool get _termsDirty => _signature(_terms) != _termsBaseline;

  /// Web `run`: thao tác ghi, nhận bản mới, báo kết quả.
  Future<bool> _run(Future<CrmContractDetail> Function() work, {String? success}) async {
    setState(() => _busy = true);
    try {
      final next = await work();
      if (!mounted) return true;
      _apply(next);
      if (success != null) showCrmSnack(context, success);
      return true;
    } catch (e) {
      CrmScope.instance.onError(e);
      if (mounted) showCrmSnack(context, crmErrorMessage(e, 'crm.contracts.action_failed'), error: true);
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<CrmContractDetail> _replaceLines(CrmContractDetail d, List<Map<String, dynamic>> lines) =>
      _repo.updateContract(d.id, {'revision': d.revision, 'lines': lines});

  Future<bool> _act(CrmContractDetail d, String action, {String? reason, String? signedDate}) => _run(
    () => _repo.contractAction(d.id, action, d.revision, reason: reason, signedDate: signedDate),
    success: 'crm.contracts.done.$action'.tr(),
  );

  Future<void> _confirm(CrmContractDetail d) async {
    String signedDate = (d.signedDate != null && d.signedDate!.isNotEmpty) ? d.signedDate! : crmTodayVn();
    final confirmed = await showCrmSheet<bool>(
      context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => CrmFormSheet(
          title: 'crm.contracts.confirm_title'.tr(),
          submitLabel: 'crm.contracts.confirm_ok'.tr(),
          onSubmit: () => Navigator.of(ctx).pop(true),
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                'crm.contracts.confirm_message'.tr(),
                style: const TextStyle(fontSize: 13.5, color: CrmColors.body, height: 1.45),
              ),
            ),
            CrmField(
              label: 'crm.contracts.form.signed_date'.tr(),
              child: CrmDateField(value: signedDate, onChanged: (v) => setSheet(() => signedDate = v)),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true && mounted) {
      await _act(d, 'confirm', signedDate: signedDate.isEmpty ? null : signedDate);
    }
  }

  Future<void> _askReason(CrmContractDetail d, String action) async {
    await showCrmReasonPrompt(
      context,
      title: 'crm.contracts.reason.$action.title'.tr(),
      label: 'crm.contracts.reason.$action.label'.tr(),
      confirmLabel: 'crm.common.confirm'.tr(),
      danger: action == 'cancel',
      maxLength: 2000,
      onSubmit: (r) async => await _act(d, action, reason: r) ? null : 'crm.common.error_generic'.tr(),
    );
  }

  Future<void> _edit(CrmContractDetail d) async {
    final saved = await showCrmContractForm(context, contract: d);
    if (saved == null || !mounted) return;
    _apply(saved);
    showCrmSnack(context, 'crm.contracts.saved'.tr());
  }

  Future<void> _addLine(CrmContractDetail d) async {
    await showCrmMaterialPicker(
      context,
      title: 'crm.contracts.lines.add_title'.tr(),
      withPrice: true,
      quantityOptional: true,
      onPick: (picked) async {
        // Lỗi ném lại để sheet giữ nguyên và hiện lời nhắn.
        final next = await _replaceLines(d, [
          ...d.lines.map((l) => l.toRequest()),
          {
            'materialId': picked.material.id,
            'quantity': picked.quantity,
            'unitPrice': picked.unitPrice ?? 0,
            'vatRate': picked.vatRate,
          },
        ]);
        if (!mounted) return;
        _apply(next);
        showCrmSnack(context, 'crm.contracts.lines.added'.tr());
      },
    );
  }

  Future<void> _replaceMissingMaterial(CrmContractDetail d, CrmContractLine line) async {
    await showCrmMaterialPicker(
      context,
      title: 'crm.material_missing.replace_title'.tr(),
      withPrice: true,
      quantityOptional: true,
      onPick: (picked) async {
        final next = await _replaceLines(d, [
          for (final l in d.lines)
            l.id == line.id
                ? l.toRequest(
                    materialId: picked.material.id,
                    unit: picked.material.unit,
                    quantity: picked.quantity,
                    replaceQuantity: true,
                    unitPrice: picked.unitPrice,
                    vatRate: picked.vatRate,
                  )
                : l.toRequest(),
        ]);
        if (!mounted) return;
        _apply(next);
        showCrmSnack(context, 'crm.material_missing.replaced'.tr());
      },
    );
  }

  Future<void> _removeLine(CrmContractDetail d, CrmContractLine line) async {
    final ok = await showCrmConfirm(
      context,
      title: 'crm.contracts.lines.remove_confirm'.tr(),
      confirmLabel: 'crm.contracts.remove'.tr(),
      danger: true,
    );
    if (!ok || !mounted) return;
    await _run(
      () => _replaceLines(d, d.lines.where((l) => l.id != line.id).map((l) => l.toRequest()).toList()),
      success: 'crm.contracts.lines.removed'.tr(),
    );
  }

  void _addTerm() => setState(
    () => _terms = [
      ..._terms,
      CrmTermDraft(
        key: 'new-${DateTime.now().microsecondsSinceEpoch}',
        name: 'crm.contracts.terms.default_name'.tr(args: {'n': _terms.length + 1}),
        mode: 'percent',
        value: '',
        condition: 'SIGN',
        dueDate: '',
        dueDays: '',
        note: '',
      ),
    ],
  );

  void _removeTerm(int index) {
    final removed = _terms[index];
    setState(() => _terms = [..._terms]..removeAt(index));
    _disposeLater([removed]);
  }

  void _resetTerms(CrmContractDetail d) {
    _disposeLater(_terms);
    setState(() => _terms = d.paymentTerms.map(CrmTermDraft.fromTerm).toList());
  }

  Future<void> _saveTerms(CrmContractDetail d) => _run(
    () => _repo.savePaymentTerms(d.id, d.revision, [for (var i = 0; i < _terms.length; i++) _terms[i].toRequest(i)]),
    success: 'crm.contracts.terms.saved'.tr(),
  );

  Future<void> _trigger(CrmContractDetail d, CrmPaymentTerm term) async {
    final done = await showCrmTermTriggerSheet(
      context,
      term: term,
      onSubmit: (date) async {
        await _repo.triggerPaymentTerm(d.id, term.id, date);
      },
    );
    if (!done || !mounted) return;
    showCrmSnack(context, 'crm.contracts.terms.triggered'.tr());
    await _load();
  }

  Future<void> _openThen(Future<void> Function() open) async {
    await open();
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final d = _detail;
    return Scaffold(
      backgroundColor: CrmColors.bg,
      appBar: crmAppBar(
        context,
        d == null ? CrmView.contracts.label : 'crm.contracts.detail_title'.tr(args: {'code': d.code}),
        subtitle: d?.title,
      ),
      body: CrmPageGuard(
        view: CrmView.contracts,
        onAllowed: _load,
        builder: (context, status) {
          if (d == null) {
            if (_error != null) return CrmStateView(error: _error, onRetry: _load);
            return const CrmStateView(loading: true);
          }
          return RefreshIndicator(onRefresh: _load, child: _content(d, status.capabilities));
        },
      ),
    );
  }

  Widget _content(CrmContractDetail d, CrmCapabilities caps) {
    final actions = crmContractActions(d.status, caps);
    final editable = actions.contains(CrmContractAction.edit);
    final missingLines = d.missingMaterialLines;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
      children: [
        if (missingLines.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: WebPalette.danger50Xfef2f2,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: WebPalette.danger100Xfecaca),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(LucideIcons.triangleAlert, size: 18, color: WebPalette.danger500),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'crm.contracts.material_missing_warning'.tr(args: {'count': missingLines.length}),
                    style: const TextStyle(fontSize: 12.5, color: WebPalette.danger700X991b1b, fontWeight: FontWeight.w500),
                  ),
                ),
              ],
            ),
          ),
        _infoCard(d, actions),
        _linesCard(d, editable),
        CrmContractTermsCard(
          detail: d,
          terms: _terms,
          editable: editable,
          dirty: _termsDirty,
          busy: _busy,
          caps: caps,
          onChanged: () => setState(() {}),
          onAdd: _addTerm,
          onRemove: _removeTerm,
          onSave: () => _saveTerms(d),
          onReset: () => _resetTerms(d),
          onTrigger: (term) => _trigger(d, term),
        ),
        _ordersCard(d),
        CrmDocumentsPanel(entityType: 'contract', entityId: d.id, showTitle: true),
        const SizedBox(height: 12),
        CrmHistoryCard(
          history: d.history,
          statusLabel: (s) => kCrmContractStatuses.contains(s) ? crmContractStatusLabel(s) : null,
        ),
        RelatedProjectsCard(kind: 'crm.contract', objectId: d.id, margin: const EdgeInsets.only(top: 12)),
      ],
    );
  }

  Widget _infoCard(CrmContractDetail d, List<CrmContractAction> actions) {
    final scope = CrmScope.instance;
    final reservation = d.reservation;
    return CrmCard(
      title: 'crm.contracts.info'.tr(),
      trailing: CrmStatusPill(label: crmContractStatusLabel(d.status), tone: crmContractStatusTone(d.status)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CrmInfoRow(label: 'crm.contracts.f.title'.tr(), value: d.title),
          CrmInfoRow(label: 'crm.contracts.f.type'.tr(), value: crmContractTypeLabel(d.type)),
          CrmInfoRow(
            label: 'crm.contracts.f.customer'.tr(),
            child: CrmLinkText(
              '${d.customerCode} - ${d.customerName}',
              onTap: () => _openThen(() => CrmRoutes.openCustomer(context, d.customerId)),
            ),
          ),
          if (d.quoteId != null)
            CrmInfoRow(
              label: 'crm.contracts.f.quote'.tr(),
              child: CrmLinkText(
                d.quoteCode ?? '',
                onTap: () => _openThen(() => CrmRoutes.openQuote(context, d.quoteId!)),
              ),
            ),
          CrmInfoRow(label: 'crm.contracts.f.validity'.tr(), value: crmValidityText(d.validFrom, d.validTo)),
          if (d.signedDate != null && d.signedDate!.isNotEmpty)
            CrmInfoRow(label: 'crm.contracts.f.signed_date'.tr(), value: formatCrmDay(d.signedDate)),
          CrmInfoRow(label: 'crm.contracts.f.value'.tr(), value: formatCrmMoney(d.value)),
          if (d.warrantyMonths != null)
            CrmInfoRow(
              label: 'crm.contracts.f.warranty'.tr(),
              value: 'crm.contracts.f.months'.tr(args: {'n': d.warrantyMonths}),
            ),
          if (reservation != null)
            CrmInfoRow(
              label: 'crm.contracts.f.reservation'.tr(),
              value: [
                reservation.reservationCode,
                crmReservationStatusLabel(reservation.status),
                if (reservation.expiresAt != null)
                  'crm.contracts.f.reservation_until'.tr(args: {'at': formatCrmDateTime(reservation.expiresAt)}),
              ].join(' · '),
            ),
          CrmInfoRow(label: 'crm.contracts.f.owner'.tr(), value: scope.personName(d.ownerUserId)),
          if (d.note != null && d.note!.isNotEmpty) CrmInfoRow(label: 'crm.contracts.f.note'.tr(), value: d.note),
          const SizedBox(height: 6),
          CrmObjectApprovalCard(
            approval: d.approval,
            isContract: true,
            canWrite: actions.contains(CrmContractAction.edit),
            busy: _busy,
            loadProgress: () => _repo.loadApprovalProgress(d.id),
            onSubmit: () => _run(() => _repo.submitApproval(d.id), success: 'crm.approval.done_submit'.tr()),
            onWithdraw: () => _run(() => _repo.withdrawApproval(d.id), success: 'crm.approval.done_withdraw'.tr()),
          ),
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (actions.contains(CrmContractAction.edit))
                  CrmButton(label: 'crm.contracts.edit'.tr(), outlined: true, onPressed: _busy ? null : () => _edit(d)),
                if (actions.contains(CrmContractAction.confirm) && !(d.approval?.blocksConfirm ?? false))
                  CrmButton(
                    label: 'crm.contracts.confirm'.tr(),
                    onPressed: _busy || _termsDirty ? null : () => _confirm(d),
                  ),
                if (actions.contains(CrmContractAction.complete))
                  CrmButton(
                    label: 'crm.contracts.complete'.tr(),
                    outlined: true,
                    onPressed: _busy ? null : () => _askReason(d, 'complete'),
                  ),
                if (actions.contains(CrmContractAction.liquidate))
                  CrmButton(
                    label: 'crm.contracts.liquidate'.tr(),
                    outlined: true,
                    onPressed: _busy ? null : () => _askReason(d, 'liquidate'),
                  ),
                if (actions.contains(CrmContractAction.cancel))
                  CrmButton(
                    label: 'crm.contracts.cancel'.tr(),
                    outlined: true,
                    danger: true,
                    onPressed: _busy ? null : () => _askReason(d, 'cancel'),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _linesCard(CrmContractDetail d, bool editable) {
    final linesEditable = editable && !d.isFromQuote;
    return CrmCard(
      title: 'crm.contracts.lines.title'.tr(),
      trailing: linesEditable
          ? TextButton.icon(
              onPressed: _busy ? null : () => _addLine(d),
              icon: const Icon(LucideIcons.plus, size: 18),
              label: Text('crm.contracts.lines.add'.tr()),
            )
          : null,
      child: d.lines.isEmpty
          ? Text('crm.contracts.lines.empty'.tr(), style: const TextStyle(fontSize: 13, color: CrmColors.muted))
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (d.isFromQuote && editable)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(
                      'crm.contracts.lines.from_quote_locked'.tr(),
                      style: const TextStyle(fontSize: 12, color: CrmColors.muted, fontStyle: FontStyle.italic),
                    ),
                  ),
                for (final line in d.lines) _lineTile(d, line, linesEditable, canReplaceMissing: linesEditable),
              ],
            ),
    );
  }

  Widget _lineTile(CrmContractDetail d, CrmContractLine line, bool editable, {bool canReplaceMissing = false}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: CrmColors.bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: CrmColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CrmCodeBadge('#${line.lineNo}'),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${line.materialCode} ${line.materialName}',
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: CrmColors.text),
                    ),
                    if (line.materialMissing) ...[
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          CrmStatusPill(label: 'crm.material_missing.label'.tr(), tone: CrmTone.danger, dense: true),
                          if (canReplaceMissing)
                            TextButton(
                              onPressed: _busy ? null : () => _replaceMissingMaterial(d, line),
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: Text('crm.material_missing.replace'.tr(), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                            ),
                        ],
                      ),
                      if (line.materialCodeInKho)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            'crm.material_missing.recreated_note'.tr(),
                            style: const TextStyle(fontSize: 11, color: CrmColors.danger),
                          ),
                        ),
                    ],
                  ],
                ),
              ),
              if (line.isService) CrmStatusPill(label: 'crm.contracts.lines.service'.tr(), dense: true),
              if (editable)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'crm.contracts.remove'.tr(),
                  icon: const Icon(LucideIcons.trash2, size: 20, color: CrmColors.danger),
                  onPressed: _busy ? null : () => _removeLine(d, line),
                ),
            ],
          ),
          const SizedBox(height: 4),
          CrmInfoRow(
            label: 'crm.contracts.lines.quantity'.tr(),
            value: line.quantity == null
                ? 'crm.contracts.lines.by_order'.tr()
                : '${formatCrmQuantity(line.quantity)} ${line.unit}',
          ),
          CrmInfoRow(label: 'crm.contracts.lines.frame_price'.tr(), value: formatCrmMoney(line.unitPrice)),
          CrmInfoRow(label: 'crm.contracts.lines.vat'.tr(), value: formatCrmPercent(line.vatRate)),
          CrmInfoRow(
            label: 'crm.contracts.lines.amount'.tr(),
            value: line.lineAmount == null ? '' : formatCrmMoney(line.lineAmount),
          ),
        ],
      ),
    );
  }

  Widget _ordersCard(CrmContractDetail d) {
    return CrmCard(
      title: 'crm.contracts.orders_title'.tr(),
      child: d.orders.isEmpty
          ? Text('crm.contracts.orders_empty'.tr(), style: const TextStyle(fontSize: 13, color: CrmColors.muted))
          : Column(
              children: [
                for (final o in d.orders)
                  InkWell(
                    onTap: () => _openThen(() => CrmRoutes.openOrder(context, o.id)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  o.code,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: CrmColors.link,
                                  ),
                                ),
                                Text(
                                  formatCrmDay(o.orderDate),
                                  style: const TextStyle(fontSize: 12, color: CrmColors.muted),
                                ),
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              CrmStatusPill(
                                dense: true,
                                label: crmOrderStatusLabel(o.status),
                                tone: crmOrderStatusTone(o.status),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                formatCrmMoney(o.totalAmount),
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}
