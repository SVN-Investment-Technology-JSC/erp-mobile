import 'dart:math';
import '../../../../shared/widgets/related_projects_card.dart';
import 'package:flutter/material.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../../../shared/widgets/in_app_file_viewer_screen.dart';
import '../../../../core/utils/app_toast.dart';
import '../../domain/models/finance_models.dart';
import '../finance_routes.dart';
import '../utils/finance_format.dart';
import '../utils/finance_labels.dart';
import '../utils/finance_scope.dart';
import '../utils/finance_voucher_rules.dart';
import '../widgets/common/finance_page_guard.dart';
import '../widgets/common/finance_ui.dart';
import '../widgets/voucher_detail/voucher_detail_action_bar.dart';
import '../widgets/voucher_detail/voucher_detail_general_card.dart';
import '../widgets/voucher_detail/voucher_detail_header.dart';
import '../widgets/voucher_detail/voucher_detail_misc_cards.dart';
import '../widgets/voucher_detail/voucher_detail_parts.dart';
import '../widgets/voucher_detail/voucher_detail_process_panels.dart';
import '../widgets/voucher_detail/voucher_post_approval_dialogs.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

const _k = 'finance.voucher_detail';

/// Chi tiết phiếu thu/chi/chuyển tiền (web `voucher-detail-screen.tsx`): xem đủ thông tin và làm mọi thao tác
/// mà server cho phép (`voucher.permissions`).
class FinanceVoucherDetailScreen extends StatefulWidget {
  final String voucherId;
  // Đóng: pop(true) nếu phiếu đã thay đổi.
  const FinanceVoucherDetailScreen({super.key, required this.voucherId});

  @override
  State<FinanceVoucherDetailScreen> createState() => _FinanceVoucherDetailScreenState();
}

class _FinanceVoucherDetailScreenState extends State<FinanceVoucherDetailScreen> {
  final _repo = FinanceScope.instance.repository;
  FinanceVoucher? _voucher;
  bool _loading = true;
  String? _error;
  bool _busy = false;
  bool _changed = false;
  String? _openingAttachmentId;

  Future<void> _load() async {
    try {
      final v = await _repo.getVoucher(widget.voucherId);
      if (!mounted) return;
      setState(() {
        _voucher = v;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      FinanceScope.instance.onError(e);
      if (!mounted) return;
      setState(() {
        _error = financeErrorMessage(e, '$_k.load_error');
        _loading = false;
      });
    }
  }

  /// Chạy một thao tác trả về phiếu mới; thành công thì thay phiếu đang xem.
  Future<void> _act(Future<FinanceVoucher> Function() call, String successKey) async {
    setState(() => _busy = true);
    try {
      final v = await call();
      if (!mounted) return;
      setState(() {
        _voucher = v;
        _changed = true;
        _busy = false;
      });
      AppToast.success(context, successKey.tr());
    } catch (e) {
      FinanceScope.instance.onError(e);
      if (!mounted) return;
      setState(() => _busy = false);
      AppToast.error(context, financeErrorMessage(e));
    }
  }

  /// Mã chống gửi trùng cho mỗi lần bấm (dạng UUID v4, như web `newFinanceIdempotencyKey`).
  String _idempotencyKey() {
    final r = Random.secure();
    final b = List<int>.generate(16, (_) => r.nextInt(256));
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
  }

  bool get _viaProcedure => _voucher?.approvalMode == FinanceApprovalMode.procedure;

  Future<void> _openForm() async {
    final v = _voucher;
    if (v == null) return;
    final saved = await FinanceRoutes.openVoucherForm(context, v.kind, voucherId: v.id, openDetailAfterSave: false);
    if (!mounted || saved == null) return;
    _changed = true;
    await _load();
  }

  Future<void> _post() async {
    final v = _voucher!;
    final ok = await showFinanceConfirm(context,
        title: '$_k.action.post_title'.tr(),
        message: '$_k.action.post_message'.tr(),
        confirmLabel: '$_k.action.post'.tr());
    if (!ok || !mounted) return;
    await _act(() => _repo.postSourced(v.id, revision: v.revision), '$_k.action.post_success');
  }

  Future<void> _returnSource() async {
    final v = _voucher!;
    final reason = await showFinanceReasonPrompt(context,
        title: '$_k.action.return_source'.tr(),
        message: '$_k.action.return_message'.tr(),
        label: '$_k.action.return_label'.tr(),
        hint: '$_k.action.return_hint'.tr(),
        confirmLabel: '$_k.action.return_source'.tr(),
        danger: true);
    if (reason == null || !mounted) return;
    await _act(() => _repo.returnSource(v.id, reason: reason, revision: v.revision), '$_k.action.return_success');
  }

  Future<void> _takeOver() async {
    final v = _voucher!;
    final name = v.source?.handlingByName ?? '$_k.source.someone_else'.tr();
    final ok = await showFinanceConfirm(context,
        title: '$_k.action.take_over_title'.tr(),
        message: '$_k.action.take_over_message'.tr(args: {'name': name}),
        confirmLabel: '$_k.action.take_over_ok'.tr());
    if (!ok || !mounted) return;
    await _act(() => _repo.takeOver(v.id), '$_k.action.take_over_success');
  }

  Future<void> _unpostSource() async {
    final v = _voucher!;
    final reason = await showFinanceReasonPrompt(context,
        title: '$_k.action.unpost_title'.tr(),
        message: '$_k.action.unpost_message'.tr(),
        label: '$_k.action.unpost_label'.tr(),
        hint: '$_k.action.unpost_hint'.tr(),
        confirmLabel: '$_k.action.unpost_source'.tr(),
        danger: true);
    if (reason == null || !mounted) return;
    await _act(() => _repo.unpostSource(v.id, reason: reason, revision: v.revision), '$_k.action.unpost_success');
  }

  Future<void> _submit() async {
    final ok = await showFinanceConfirm(context,
        title: '$_k.action.submit_title'.tr(),
        message: '$_k.action.submit_message'.tr(),
        confirmLabel: '$_k.action.submit'.tr());
    if (!ok || !mounted) return;
    await _act(() => _repo.submitVoucher(widget.voucherId), '$_k.action.submit_success');
  }

  Future<void> _approve() async {
    final proc = _viaProcedure;
    final ok = await showFinanceConfirm(context,
        title: '$_k.action.approve_title'.tr(),
        message: (proc ? '$_k.action.approve_message_procedure' : '$_k.action.approve_message_direct').tr(),
        confirmLabel: '$_k.action.approve'.tr());
    if (!ok || !mounted) return;
    final id = widget.voucherId;
    await _act(
      () => proc
          ? _repo.procedureAction(id, action: 'approve', idempotencyKey: _idempotencyKey())
          : _repo.approveVoucher(id),
      proc ? '$_k.action.approve_success_procedure' : '$_k.action.approve_success',
    );
  }

  Future<void> _reject() async {
    final reason = await showFinanceReasonPrompt(context,
        title: '$_k.action.reject_title'.tr(),
        label: '$_k.action.reject_label'.tr(),
        hint: '$_k.action.reject_hint'.tr(),
        confirmLabel: '$_k.action.reject'.tr(),
        danger: true);
    if (reason == null || !mounted) return;
    final id = widget.voucherId;
    final proc = _viaProcedure;
    await _act(
      () => proc
          ? _repo.procedureAction(id, action: 'reject', comment: reason, idempotencyKey: _idempotencyKey())
          : _repo.rejectVoucher(id, note: reason),
      '$_k.action.reject_success',
    );
  }

  /// Huỷ phiếu (web `cancelVoucher`): chưa ghi sổ thì xoá hẳn, đã ghi sổ thì đảo bút toán rồi ẩn; xong thì rời trang
  /// vì phiếu không còn trong danh sách. Lý do không bắt buộc (web không hỏi), nhập thì lưu vào lịch sử.
  Future<void> _cancel() async {
    final reason = await showFinanceReasonPrompt(context,
        title: '$_k.action.cancel'.tr(),
        message: '$_k.action.cancel_message'.tr(),
        label: '$_k.action.cancel_label'.tr(),
        hint: '$_k.action.cancel_hint'.tr(),
        confirmLabel: '$_k.action.cancel'.tr(),
        required: false,
        danger: true);
    if (reason == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final result = await _repo.cancelVoucher(widget.voucherId, note: reason);
      if (!mounted) return;
      final code = result.code.isNotEmpty ? result.code : (_voucher?.code ?? '');
      AppToast.success(
        context,
        (result.deleted ? '$_k.action.cancel_deleted' : '$_k.action.cancel_reversed').tr(args: {'code': code}),
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      FinanceScope.instance.onError(e);
      if (!mounted) return;
      setState(() => _busy = false);
      AppToast.error(context, financeErrorMessage(e));
    }
  }

  /// Phiếu đã duyệt: liên kết/đổi dự án hạch toán (hộp thoại tự gọi API; xong thì thay phiếu đang xem).
  Future<void> _linkProject() async {
    final v = _voucher;
    if (v == null) return;
    final saved = await showLinkProjectDialog(context, v);
    if (saved == null || !mounted) return;
    setState(() {
      _voucher = saved;
      _changed = true;
    });
    AppToast.success(context, '$_k.post_approval.link_success'.tr());
  }

  /// Phiếu đã duyệt: người đã duyệt sửa nội dung, diễn giải.
  Future<void> _editApproved() async {
    final v = _voucher;
    if (v == null) return;
    final saved = await showEditApprovedDialog(context, v);
    if (saved == null || !mounted) return;
    setState(() {
      _voucher = saved;
      _changed = true;
    });
    AppToast.success(context, '$_k.post_approval.edit_success'.tr());
  }

  /// Nhân bản (web `new?from=<id>`): phiếu mới điền sẵn như phiếu này nhưng là phiếu thường, không gắn hồ sơ Quy trình.
  Future<void> _duplicate() async {
    final v = _voucher;
    if (v == null) return;
    await FinanceRoutes.openVoucherForm(context, v.kind, fromVoucherId: v.id);
  }

  Future<void> _reverse() async {
    final reason = await showFinanceReasonPrompt(context,
        title: '$_k.action.reverse'.tr(),
        message: '$_k.action.reverse_message'.tr(),
        label: '$_k.action.cancel_label'.tr(),
        hint: '$_k.action.reverse_hint'.tr(),
        confirmLabel: '$_k.action.reverse_ok'.tr(),
        danger: true);
    if (reason == null || !mounted) return;
    await _act(() => _repo.reverseVoucher(widget.voucherId, note: reason), '$_k.action.reverse_success');
  }

  Future<void> _delete() async {
    final ok = await showFinanceConfirm(context,
        title: '$_k.action.delete_title'.tr(),
        message: '$_k.action.delete_message'.tr(),
        confirmLabel: '$_k.action.delete'.tr(),
        danger: true);
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      await _repo.deleteVoucher(widget.voucherId);
      if (!mounted) return;
      AppToast.success(context, '$_k.action.delete_success'.tr());
      Navigator.of(context).pop(true);
    } catch (e) {
      FinanceScope.instance.onError(e);
      if (!mounted) return;
      setState(() => _busy = false);
      AppToast.error(context, financeErrorMessage(e));
    }
  }

  Future<void> _openAttachment(FinanceVoucherAttachment file) async {
    setState(() => _openingAttachmentId = file.id);
    try {
      final url = await _repo.getAttachmentDownloadUrl(widget.voucherId, file.id);
      if (!mounted) return;
      if (url == null || url.trim().isEmpty) {
        AppToast.error(context, '$_k.attachment_open_failed'.tr());
        return;
      }
      await InAppFileViewerScreen.open(
        context,
        fileName: file.fileName,
        url: url,
        contentType: file.contentType,
      );
    } catch (e) {
      FinanceScope.instance.onError(e);
      if (!mounted) return;
      AppToast.error(context, financeErrorMessage(e));
    } finally {
      if (mounted) setState(() => _openingAttachmentId = null);
    }
  }

  /// Thao tác theo đúng thứ tự nút của web ([financeVoucherActions]), chỉ theo `voucher.permissions`.
  List<VoucherDetailAction> _actions(FinanceVoucher v, FinanceCapabilities caps) {
    String t(String key) => '$_k.action.$key'.tr();
    VoucherDetailAction build(FinanceVoucherAction a) => switch (a) {
          FinanceVoucherAction.editSourced =>
            VoucherDetailAction(label: t('edit_sourced'), icon: LucideIcons.pencil, onPressed: _openForm),
          FinanceVoucherAction.returnSource => VoucherDetailAction(
              label: t('return_source'), icon: LucideIcons.reply, style: VoucherActionStyle.danger, onPressed: _returnSource),
          FinanceVoucherAction.post => VoucherDetailAction(
              label: t('post'), icon: LucideIcons.copyCheck, style: VoucherActionStyle.primary, onPressed: _post),
          FinanceVoucherAction.takeOver =>
            VoucherDetailAction(label: t('take_over'), icon: LucideIcons.userCheck, onPressed: _takeOver),
          FinanceVoucherAction.unpostSource => VoucherDetailAction(
              label: t('unpost_source'), icon: LucideIcons.undo2, style: VoucherActionStyle.danger, onPressed: _unpostSource),
          FinanceVoucherAction.retryReversal => VoucherDetailAction(
              label: t('retry_reversal'),
              icon: LucideIcons.refreshCw,
              onPressed: () => _act(() => _repo.retrySourceReversal(v.id), '$_k.action.retry_reversal_success'),
            ),
          FinanceVoucherAction.edit => VoucherDetailAction(label: t('edit'), icon: LucideIcons.pencil, onPressed: _openForm),
          FinanceVoucherAction.submit => VoucherDetailAction(
              label: t('submit'), icon: LucideIcons.send, style: VoucherActionStyle.primary, onPressed: _submit),
          FinanceVoucherAction.approve => VoucherDetailAction(
              label: t('approve'), icon: LucideIcons.check, style: VoucherActionStyle.primary, onPressed: _approve),
          FinanceVoucherAction.reject => VoucherDetailAction(
              label: t('reject'), icon: LucideIcons.x, style: VoucherActionStyle.danger, onPressed: _reject),
          FinanceVoucherAction.retryProcedure => VoucherDetailAction(
              label: v.procedure?.syncStatus == 'CONFLICT' ? t('reapply') : t('retry'),
              icon: LucideIcons.refreshCw,
              onPressed: () => _act(() => _repo.retryProcedure(v.id), '$_k.action.retry_success'),
            ),
          FinanceVoucherAction.linkProject =>
            VoucherDetailAction(label: t('link_project'), icon: LucideIcons.link2, onPressed: _linkProject),
          FinanceVoucherAction.editApproved =>
            VoucherDetailAction(label: t('edit_approved'), icon: LucideIcons.pencil, onPressed: _editApproved),
          FinanceVoucherAction.duplicate =>
            VoucherDetailAction(label: t('duplicate'), icon: LucideIcons.copy, onPressed: _duplicate),
          FinanceVoucherAction.cancel => VoucherDetailAction(label: t('cancel'), icon: LucideIcons.ban, onPressed: _cancel),
          FinanceVoucherAction.reverse => VoucherDetailAction(
              label: t('reverse'), icon: LucideIcons.undo2, style: VoucherActionStyle.danger, onPressed: _reverse),
          FinanceVoucherAction.delete =>
            VoucherDetailAction(label: t('delete'), icon: LucideIcons.trash2, onPressed: _delete),
        };
    return financeVoucherActions(v, canDuplicate: caps.of(v.kind).create).map(build).toList();
  }

  @override
  Widget build(BuildContext context) {
    final v = _voucher;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        backgroundColor: FinanceColors.bg,
        appBar: financeAppBar(context, v?.kind.name ?? ''),
        // Như web finance-shell: chờ tải quyền; loại phiếu chỉ biết sau khi tải nên kiểm `canOpenKind` sau đó.
        body: FinancePageGuard(
          page: null,
          onAllowed: _load,
          builder: (context, caps) {
            if (v == null) return FinanceStateView(loading: _loading, error: _error, onRetry: _retryLoad);
            if (!caps.canOpenKind(v.kind)) return const FinanceNoAccessView();
            return _body(v);
          },
        ),
        bottomNavigationBar: v == null
            ? null
            : ValueListenableBuilder<FinanceCapabilities?>(
                valueListenable: FinanceScope.instance.capabilities,
                builder: (context, caps, _) => caps != null && caps.canOpenKind(v.kind)
                    ? VoucherDetailActionBar(actions: _actions(v, caps), busy: _busy)
                    : const SizedBox.shrink(),
              ),
      ),
    );
  }

  void _retryLoad() {
    setState(() {
      _loading = true;
      _error = null;
    });
    _load();
  }

  /// Khung báo thiếu thông tin (web `missingMessage` + nút "Bổ sung thông tin") và lý do chưa duyệt ghi sổ được
  /// (web: nút "Duyệt ghi sổ" mờ kèm giải thích; trên điện thoại không có tooltip nên hiện thành dòng thông báo).
  List<Widget> _notices(FinanceVoucher v) {
    final missing = financeMissingFieldsMessage(v.kind, v.missingFields);
    final blocked = financeApproveBlockedReason(v);
    return [
      if (missing.isNotEmpty)
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
          decoration: BoxDecoration(
            color: WebPalette.primary50,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: WebPalette.primary300Xfde68a),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text.rich(
                TextSpan(children: [
                  TextSpan(text: '$_k.missing_title'.tr(), style: const TextStyle(fontWeight: FontWeight.w600)),
                  TextSpan(text: ' $missing'),
                ]),
                style: const TextStyle(fontSize: 13, color: WebPalette.warning800X78350f, height: 1.4),
              ),
              if (financeCanFillMissing(v))
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: _busy ? null : _openForm,
                    icon: const Icon(LucideIcons.pencil, size: 16),
                    label: Text('$_k.missing_fill'.tr()),
                  ),
                ),
            ],
          ),
        ),
      if (blocked != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: VoucherDetailNotice(
            tone: VoucherNoticeTone.neutral,
            text: '$_k.approve_blocked'.tr(args: {'reason': blocked}),
          ),
        ),
    ];
  }

  Widget _body(FinanceVoucher v) {
    final source = v.approvalMode == FinanceApprovalMode.inherited ? v.source : null;
    final attachments = v.attachments.where((a) => !a.isNoteImage).toList();
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          if (_busy) const LinearProgressIndicator(minHeight: 2, color: FinanceColors.primary),
          VoucherDetailHeader(voucher: v),
          ..._notices(v),
          if (source != null) VoucherSourcePanel(source: source),
          VoucherGeneralCard(voucher: v, source: source),
          if (v.procedure != null) VoucherProcedurePanel(procedure: v.procedure!),
          if (v.kind != FinanceVoucherKind.transfer) VoucherLinesCard(voucher: v),
          if (attachments.isNotEmpty)
            VoucherAttachmentsCard(
              attachments: attachments,
              openingId: _openingAttachmentId,
              onOpen: _openAttachment,
            ),
          VoucherRelatedCard(voucher: v),
          VoucherNoteCard(voucher: v),
          VoucherHistoryCard(events: v.events),
          RelatedProjectsCard(kind: 'finance.${v.kind.name}', objectId: v.id, margin: const EdgeInsets.only(top: 12)),
        ],
      ),
    );
  }
}
