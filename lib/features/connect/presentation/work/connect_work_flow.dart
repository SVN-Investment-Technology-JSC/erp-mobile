import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../../core/utils/money_input_formatter.dart';
import '../../../../shared/widgets/app_bottom_sheet.dart';
import '../../data/api/connect_http.dart';
import '../../data/connect_work_api.dart';
import '../../domain/connect_work.dart';
import '../connect_icon_names.dart';
import 'connect_work_style.dart';
import 'connect_work_thread.dart' show openConnectWorkLink;

/// Câu lỗi hiện cho người dùng: lỗi nghiệp vụ của máy chủ / phân hệ gốc (có câu) giữ nguyên, còn lại câu chung.
String connectWorkError(Object e, String fallbackKey) =>
    e is ConnectApiException && !e.network && (e.message ?? '').isNotEmpty ? e.message! : fallbackKey.tr();

/// "⚡ Biến thành…" (mẫu màn 15) → form điền sẵn (màn 16 cho Maintenance) → kết quả. Chỉ loại nhân viên được tạo (quyền + phân hệ đang bật,
/// máy chủ kiểm lại). [only]: nút "Tạo ticket từ chat" chỉ cho Maintenance / Support. Tạo xong: có chat phiếu thì mở luôn chat phiếu
/// ([onOpenConversation]); việc phụ không làm được (`warnings`) báo ngay.
Future<ConnectWorkCreated?> showConnectWorkFlow(
  BuildContext context, {
  required ConnectWorkCapabilities caps,
  required String conversationId,
  String? messageId,
  ConnectWorkKind? suggested,
  List<ConnectWorkKind>? only,
  ConnectWorkKind? initialKind,
  Future<void> Function(String conversationId)? onOpenConversation,
  ConnectWorkRepository? repository,
}) async {
  final allowed = caps.allowedKinds(only);
  var kind = initialKind != null && allowed.contains(initialKind) ? initialKind : (allowed.length == 1 ? allowed.first : null);
  final messenger = ScaffoldMessenger.maybeOf(context);
  while (true) {
    final chooserShown = kind == null;
    if (kind == null) {
      if (!context.mounted) return null;
      kind = await showConnectWorkChooser(context, allowed: allowed, suggested: suggested);
    }
    if (kind == null || !context.mounted) return null;
    final created = await Navigator.of(context).push<Object?>(MaterialPageRoute(
      builder: (_) => ConnectWorkFormScreen(
        kind: kind!,
        conversationId: conversationId,
        messageId: messageId,
        tenantName: caps.tenantName,
        repository: repository ?? ConnectWork.repository,
        canGoBack: chooserShown && allowed.length > 1,
        opensTicketChat: onOpenConversation != null,
      ),
    ));
    if (created == ConnectWorkFormScreen.back && chooserShown) {
      kind = null;
      if (!context.mounted) return null;
      continue;
    }
    if (created is! ConnectWorkCreated) return null;
    ConnectWork.notifyLinksChanged();
    final ticket = created.ticketConversationId;
    if (ticket != null && onOpenConversation != null) {
      if (created.warnings.isNotEmpty) {
        messenger?.showSnackBar(SnackBar(key: const Key('workWarnings'), content: Text(created.warnings.join('\n')), behavior: SnackBarBehavior.floating, duration: const Duration(seconds: 6)));
      }
      await onOpenConversation(ticket);
    }
    return created;
  }
}

/// Hộp chọn loại (mẫu màn 15): thẻ trắng, dòng biểu tượng + tên, loại gợi ý tô vàng chữ đậm.
Future<ConnectWorkKind?> showConnectWorkChooser(BuildContext context, {required List<ConnectWorkKind> allowed, ConnectWorkKind? suggested}) {
  return showAppModalBottomSheet<ConnectWorkKind>(
    context: context,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
    builder: (ctx) => ListView(
      key: const Key('workChooser'),
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      children: [
        const Text('⚡ Biến thành…', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: ConnectWorkStyle.ink)),
        const SizedBox(height: 6),
        if (allowed.isEmpty)
          Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Text('connect.work.none_allowed'.tr(), style: const TextStyle(color: ConnectWorkStyle.muted))),
        for (final k in allowed)
          Material(
            color: k == suggested ? ConnectWorkStyle.suggestBg : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
            child: InkWell(
              key: Key('workKind-${k.name}'),
              borderRadius: BorderRadius.circular(6),
              onTap: () => Navigator.pop(ctx, k),
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                decoration: BoxDecoration(border: k == allowed.last ? null : const Border(bottom: BorderSide(color: ConnectWorkStyle.line))),
                child: Row(children: [
                  SizedBox(width: 26, child: connectNamedIcon(workKindInfo(k).icon, size: 18)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      workKindInfo(k).label,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: k == suggested ? FontWeight.w700 : FontWeight.w500,
                        color: k == suggested ? ConnectWorkStyle.maintInk : ConnectWorkStyle.ink,
                      ),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        const SizedBox(height: 8),
        Text('connect.work.chooser_hint'.tr(), style: const TextStyle(fontSize: 12.5, color: ConnectWorkStyle.muted)),
      ],
    ),
  );
}

/// Form điền sẵn của một loại (web `WorkForm`). Sự cố đúng mẫu màn 16: trích tin, Thiết bị (chọn trong Kho hoặc gõ tự do), Mức độ
/// ● Khẩn cấp / Cao / Thường, "Điều người xử lý (tên công ty)" có "đang rảnh", SLA phản hồi · Hạn xử lý, "🚨 Tạo phiếu & điều người ngay".
/// Kết quả pop: [ConnectWorkCreated] (tạo xong), [back] (chọn loại khác), null (huỷ).
class ConnectWorkFormScreen extends StatefulWidget {
  const ConnectWorkFormScreen({
    super.key,
    required this.kind,
    required this.conversationId,
    required this.repository,
    this.messageId,
    this.tenantName = '',
    this.canGoBack = false,
    this.opensTicketChat = false,
  });

  /// Giá trị pop khi bấm "‹" để chọn loại khác.
  static const Object back = 'connect-work-back';

  final ConnectWorkKind kind;
  final String conversationId;
  final String? messageId;
  final String tenantName;
  final ConnectWorkRepository repository;
  final bool canGoBack;

  /// Người gọi mở được chat phiếu: tạo sự cố có chat phiếu thì đóng form ngay (không hiện trang "Đã tạo").
  final bool opensTicketChat;

  @override
  State<ConnectWorkFormScreen> createState() => _ConnectWorkFormScreenState();
}

class _ConnectWorkFormScreenState extends State<ConnectWorkFormScreen> {
  ConnectWorkDraft? _draft;
  String? _error;
  bool _busy = false;
  ConnectWorkCreated? _created;
  final _title = TextEditingController();
  final _description = TextEditingController();
  bool _attach = true;

  // Công việc
  String _projectId = '';
  final _project = TextEditingController();
  List<ConnectWorkProject> _projects = const [];
  ConnectWorkPerson? _assignee;
  final _peopleQuery = TextEditingController();
  List<ConnectWorkPerson> _people = const [];
  String _dueDate = '';
  String _taskPriority = 'normal';
  // Dự án / hợp đồng
  String _startDate = '';
  String _endDate = '';
  final _value = TextEditingController();
  // Hoá đơn
  String _contractId = '';
  List<ConnectWorkPaymentTerm> _terms = const [];
  String _termId = '';
  // Sự cố
  final _asset = TextEditingController();
  ConnectIncidentPriority _level = ConnectIncidentPriority.high;
  String? _handler;
  final _handlerQuery = TextEditingController();
  final _response = TextEditingController(text: '30');
  final _resolveHours = TextEditingController(text: '4');
  // Hỗ trợ
  final Set<String> _picked = {};
  String _cause = 'TECHNICAL_FAULT';

  Timer? _debounce;

  ConnectWorkKind get _kind => widget.kind;
  ConnectWorkKindInfo get _info => workKindInfo(_kind);

  @override
  void initState() {
    super.initState();
    _load();
    if (_kind == ConnectWorkKind.task) _searchProjects();
    if (_kind == ConnectWorkKind.task || _kind == ConnectWorkKind.support) _searchPeople();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    for (final c in [_title, _description, _project, _peopleQuery, _value, _asset, _handlerQuery, _response, _resolveHours]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = await widget.repository.draft(widget.conversationId, _kind, messageId: widget.messageId);
      if (!mounted) return;
      setState(() {
        _draft = d;
        _title.text = d.title;
        _description.text = d.description;
        _projectId = d.taskProjectId ?? '';
        _project.text = d.taskProjectName ?? '';
        final m = d.maintenance;
        if (m != null) {
          _pickLevel(m.suggestedPriority == ConnectIncidentPriority.low ? ConnectIncidentPriority.normal : m.suggestedPriority, m);
          for (final a in m.assignees) {
            if (a.free) {
              _handler = a.userId;
              break;
            }
          }
        }
        if (d.supportCauses.isNotEmpty && !d.supportCauses.any((c) => c.value == _cause)) _cause = d.supportCauses.first.value;
      });
    } catch (e) {
      if (mounted) setState(() => _error = connectWorkError(e, 'connect.work.err_load'));
    }
  }

  void _pickLevel(ConnectIncidentPriority p, [ConnectWorkMaintenanceDraft? m]) {
    _level = p;
    final sla = (m ?? _draft?.maintenance)?.slaOf(p);
    if (sla != null) {
      _response.text = '${sla.responseMinutes}';
      final h = (sla.resolveMinutes / 60 * 10).round() / 10;
      _resolveHours.text = h == h.roundToDouble() ? '${h.round()}' : '$h';
    }
  }

  void _searchProjects([String q = '']) {
    _debounce?.cancel();
    _debounce = Timer(Duration(milliseconds: q.isEmpty ? 0 : 250), () async {
      final items = await widget.repository.projects(q).catchError((Object _) => const <ConnectWorkProject>[]);
      if (mounted) setState(() => _projects = items);
    });
  }

  void _searchPeople([String q = '']) {
    _debounce?.cancel();
    _debounce = Timer(Duration(milliseconds: q.isEmpty ? 0 : 250), () async {
      final items = await widget.repository.people(q).catchError((Object _) => const <ConnectWorkPerson>[]);
      if (mounted) setState(() => _people = items);
    });
  }

  Future<void> _loadTerms(String contractId) async {
    setState(() {
      _contractId = contractId;
      _termId = '';
      _terms = const [];
    });
    if (contractId.isEmpty) return;
    try {
      final terms = await widget.repository.paymentTerms(contractId);
      if (mounted && _contractId == contractId) setState(() => _terms = terms);
    } catch (e) {
      if (mounted) setState(() => _error = connectWorkError(e, 'connect.work.err_terms'));
    }
  }

  ({String code, String name})? get _assetMatch {
    final typed = _asset.text.trim().toLowerCase();
    if (typed.isEmpty) return null;
    for (final a in _draft?.maintenance?.assets ?? const <({String code, String name})>[]) {
      if (a.code.toLowerCase() == typed || '${a.name} (${a.code})'.toLowerCase() == typed) return a;
    }
    return null;
  }

  int get _responseMinutes => (int.tryParse(_response.text.trim()) ?? 1).clamp(1, 129600);
  double get _resolveHoursValue {
    final v = double.tryParse(_resolveHours.text.trim().replaceAll(',', '.')) ?? 0.5;
    return v < 0.5 ? 0.5 : v;
  }

  bool get _canSubmit {
    if (_draft == null || _busy || _title.text.trim().isEmpty) return false;
    return switch (_kind) {
      ConnectWorkKind.task => _projectId.isNotEmpty,
      ConnectWorkKind.invoice => _contractId.isNotEmpty && _termId.isNotEmpty,
      ConnectWorkKind.maintenance => _asset.text.trim().isNotEmpty,
      ConnectWorkKind.support => _picked.isNotEmpty,
      _ => true,
    };
  }

  Map<String, dynamic> _details() {
    switch (_kind) {
      case ConnectWorkKind.task:
        return {'projectId': _projectId, 'assigneeUserId': _assignee?.userId, 'dueDate': _dueDate.isEmpty ? null : _dueDate, 'priority': _taskPriority};
      case ConnectWorkKind.project:
        return {'startDate': _startDate.isEmpty ? null : _startDate, 'endDate': _endDate.isEmpty ? null : _endDate};
      case ConnectWorkKind.contract:
        final digits = _value.text.replaceAll(RegExp(r'\D'), '');
        return {if (_startDate.isNotEmpty) 'validFrom': _startDate, 'validTo': _endDate.isEmpty ? null : _endDate, 'value': digits.isEmpty ? null : int.parse(digits)};
      case ConnectWorkKind.invoice:
        return {'contractId': _contractId, 'paymentTermId': _termId};
      case ConnectWorkKind.maintenance:
        final match = _assetMatch;
        return {
          'assetCode': match?.code,
          'assetLabel': match == null ? _asset.text.trim() : null,
          'priority': _level.wire,
          'assigneeId': _handler,
          'slaResponseMinutes': _responseMinutes,
          'slaResolveMinutes': (_resolveHoursValue * 60).round(),
        };
      case ConnectWorkKind.support:
        return {
          'cause': _cause,
          'assigneeUserId': _assignee?.userId,
          'lines': [
            for (final i in _draft?.supportItems ?? const <ConnectSupportItem>[])
              if (_picked.contains(i.key)) i.serial != null ? {'serial': i.serial} : {'orderLineId': i.orderLineId, 'quantity': i.quantity},
          ],
        };
    }
  }

  Future<void> _submit() async {
    if (!_canSubmit) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final created = await widget.repository.create(ConnectWorkCreateBody(
        kind: _kind,
        conversationId: widget.conversationId,
        messageId: _draft?.source?.id ?? widget.messageId,
        title: _title.text.trim(),
        description: _description.text,
        attachFiles: _attach,
        details: _details(),
      ));
      if (!mounted) return;
      if (created.ticketConversationId != null && widget.opensTicketChat) {
        Navigator.of(context).pop(created);
        return;
      }
      setState(() => _created = created);
    } catch (e) {
      if (mounted) setState(() => _error = connectWorkError(e, 'connect.work.err_create'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final created = _created;
    final maintenance = _kind == ConnectWorkKind.maintenance;
    return PopScope(
      canPop: created == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && created != null) Navigator.of(context).pop(created);
      },
      child: Scaffold(
        key: Key('workForm-${_kind.name}'),
        backgroundColor: Colors.white,
        appBar: AppBar(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          elevation: 0.5,
          leading: IconButton(
            key: const Key('workFormBack'),
            tooltip: widget.canGoBack ? 'connect.work.pick_other'.tr() : MaterialLocalizations.of(context).backButtonTooltip,
            icon: const Icon(LucideIcons.chevronLeft, color: ConnectWorkStyle.ink),
            onPressed: () => Navigator.of(context).pop(created ?? (widget.canGoBack ? ConnectWorkFormScreen.back : null)),
          ),
          titleSpacing: 0,
          title: Text(created == null ? _info.formTitle : 'connect.work.created_title'.tr(), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: ConnectWorkStyle.ink)),
          actions: [
            // Mẫu màn 16: "‹ Phiếu sự cố mới   Gửi".
            if (created == null)
              TextButton(
                key: const Key('workFormSendTop'),
                onPressed: _canSubmit ? _submit : null,
                style: TextButton.styleFrom(minimumSize: const Size(56, 48)),
                child: Text('connect.work.send'.tr(), style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
          ],
        ),
        body: SafeArea(
          child: created != null
              ? _done(created)
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  children: [
                    if (_draft == null && _error == null) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
                    if (_draft != null) ..._fields(_draft!),
                    if (_error != null)
                      Padding(padding: const EdgeInsets.only(top: 10), child: Text(_error!, key: const Key('workFormError'), style: const TextStyle(color: WebPalette.danger500, fontSize: 13))),
                    const SizedBox(height: 12),
                    if (maintenance)
                      FilledButton(
                        key: const Key('workSubmit'),
                        style: FilledButton.styleFrom(backgroundColor: ConnectWorkStyle.blue, foregroundColor: Colors.white, minimumSize: const Size.fromHeight(48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
                        onPressed: _canSubmit ? _submit : null,
                        child: Text(_busy ? 'connect.work.creating'.tr() : '🚨 Tạo phiếu & điều người ngay', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                      )
                    else
                      Row(children: [
                        Expanded(child: OutlinedButton(style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)), onPressed: () => Navigator.of(context).pop(), child: Text('connect.common.cancel'.tr()))),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton(
                            key: const Key('workSubmit'),
                            style: FilledButton.styleFrom(backgroundColor: ConnectWorkStyle.blue, foregroundColor: Colors.white, minimumSize: const Size.fromHeight(48)),
                            onPressed: _canSubmit ? _submit : null,
                            child: Text(_busy ? 'connect.work.creating'.tr() : (_kind == ConnectWorkKind.invoice ? 'connect.work.send_invoice'.tr() : 'connect.work.create'.tr())),
                          ),
                        ),
                      ]),
                  ],
                ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- Trường

  List<Widget> _fields(ConnectWorkDraft d) {
    final m = d.maintenance;
    return [
      _quote(d),
      if (d.warnings.isNotEmpty) ...[const SizedBox(height: 8), _warnings(d.warnings, key: const Key('workDraftWarnings'))],
      const SizedBox(height: 12),
      if (_kind == ConnectWorkKind.maintenance && m != null) ..._maintenance(m),
      _label(switch (_kind) { ConnectWorkKind.project => 'connect.work.f_project_name'.tr(), ConnectWorkKind.contract => 'connect.work.f_contract_name'.tr(), _ => 'connect.work.f_title'.tr() }),
      TextField(key: const Key('workTitle'), controller: _title, maxLength: 255, decoration: _input(counter: false), onChanged: (_) => setState(() {})),
      if (_kind != ConnectWorkKind.invoice) ...[
        _label('connect.work.f_description'.tr()),
        TextField(key: const Key('workDescription'), controller: _description, minLines: 3, maxLines: 6, maxLength: 4000, decoration: _input(counter: false)),
      ],
      if ((d.source?.attachments.length ?? 0) > 0 && _kind != ConnectWorkKind.invoice)
        SwitchListTile.adaptive(
          key: const Key('workAttach'),
          contentPadding: EdgeInsets.zero,
          value: _attach,
          onChanged: (v) => setState(() => _attach = v),
          title: Text(
            (_kind == ConnectWorkKind.maintenance ? 'connect.work.attach_copy' : 'connect.work.attach_names').tr(args: {'n': d.source!.attachments.length}),
            style: const TextStyle(fontSize: 13.5),
          ),
        ),
      if (_kind == ConnectWorkKind.task) ..._task(),
      if (_kind == ConnectWorkKind.project || _kind == ConnectWorkKind.contract) ..._dates(),
      if (_kind == ConnectWorkKind.contract) ...[
        _label('connect.work.f_value'.tr()),
        TextField(key: const Key('workValue'), controller: _value, keyboardType: TextInputType.number, inputFormatters: [MoneyInputFormatter()], decoration: _input()),
      ],
      if (_kind == ConnectWorkKind.invoice) ..._invoice(d),
      if (_kind == ConnectWorkKind.support) ..._support(d),
    ];
  }

  Widget _quote(ConnectWorkDraft d) {
    final s = d.source;
    if (s == null) return Text('connect.work.no_source'.tr(), style: const TextStyle(color: ConnectWorkStyle.muted, fontSize: 13));
    final body = s.body.isEmpty ? 'connect.work.attachment_only'.tr() : (s.body.length > 160 ? '${s.body.substring(0, 160)}…' : s.body);
    final hint = (s.attachments.isNotEmpty ? 'connect.work.quote_media' : 'connect.work.quote_text').tr();
    return Container(
      key: const Key('workQuote'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(color: ConnectWorkStyle.chipBg, borderRadius: BorderRadius.circular(10), border: Border.all(color: ConnectWorkStyle.chipBorder)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('“$body”', style: const TextStyle(fontSize: 13.5, color: WebPalette.neutral800X1f2937)),
        const SizedBox(height: 3),
        Text('$hint · ${d.customerName ?? s.senderName}', style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500X6b7280)),
      ]),
    );
  }

  Widget _warnings(List<String> items, {Key? key}) => Container(
    key: key,
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
    decoration: BoxDecoration(color: WebPalette.primary50, borderRadius: BorderRadius.circular(8), border: Border.all(color: WebPalette.primary300Xfde68a)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [for (final w in items) Text(w, style: const TextStyle(fontSize: 12.5, color: ConnectWorkStyle.suggestInk))]),
  );

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(top: 10, bottom: 4),
    child: Text(text, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: WebPalette.neutral700)),
  );

  InputDecoration _input({String? hint, bool counter = true}) => InputDecoration(
    isDense: true,
    hintText: hint,
    counterText: counter ? null : '',
    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral300Xd1d5db)),
    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral300Xd1d5db)),
  );

  // ---- Sự cố (mẫu màn 16)

  List<Widget> _maintenance(ConnectWorkMaintenanceDraft m) {
    final match = _assetMatch;
    final q = _handlerQuery.text.trim().toLowerCase();
    final handlers = [for (final a in m.assignees) if (q.isEmpty || a.name.toLowerCase().contains(q)) a].take(30).toList();
    final tenant = m.tenantName.isNotEmpty ? m.tenantName : widget.tenantName;
    return [
      _label('connect.work.f_asset'.tr()),
      Autocomplete<({String code, String name})>(
        optionsBuilder: (v) {
          final t = v.text.trim().toLowerCase();
          if (t.isEmpty) return const Iterable.empty();
          return m.assets.where((a) => a.code.toLowerCase().contains(t) || a.name.toLowerCase().contains(t)).take(20);
        },
        displayStringForOption: (a) => '${a.name} (${a.code})',
        onSelected: (a) {
          _asset.text = '${a.name} (${a.code})';
          setState(() {});
        },
        fieldViewBuilder: (context, controller, focus, onSubmit) {
          return TextField(
            key: const Key('workAsset'),
            controller: controller,
            focusNode: focus,
            decoration: _input(hint: 'connect.work.asset_hint'.tr()),
            onChanged: (v) {
              _asset.text = v;
              setState(() {});
            },
          );
        },
      ),
      if (_asset.text.trim().isNotEmpty && match == null)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text('connect.work.asset_unlisted'.tr(), key: const Key('workAssetUnlisted'), style: const TextStyle(fontSize: 12, color: ConnectWorkStyle.muted)),
        ),
      _label('connect.work.f_level'.tr()),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final l in connectIncidentFormLevels)
          Builder(builder: (_) {
            final (bg, fg, border) = ConnectWorkStyle.level(l, selected: _level == l);
            return Semantics(
              selected: _level == l,
              button: true,
              child: InkWell(
                key: Key('workLevel-${l.wire}'),
                borderRadius: BorderRadius.circular(6),
                onTap: () => setState(() => _pickLevel(l)),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 40, minWidth: 64),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6), border: Border.all(color: border)),
                  child: Text('${l == ConnectIncidentPriority.emergency ? '● ' : ''}${l.label}', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: fg)),
                ),
              ),
            );
          }),
      ]),
      _label('connect.work.f_handler'.tr(args: {'tenant': tenant})),
      if (m.assignees.length > 6)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: TextField(key: const Key('workHandlerSearch'), controller: _handlerQuery, decoration: _input(hint: 'connect.work.handler_search'.tr()), onChanged: (_) => setState(() {})),
        ),
      Container(
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: WebPalette.neutral200Xe5e7eb)),
        child: handlers.isEmpty
            ? Padding(padding: const EdgeInsets.all(10), child: Text('connect.work.handler_none'.tr(), style: const TextStyle(fontSize: 12.5, color: ConnectWorkStyle.muted)))
            : Column(children: [
                for (final a in handlers)
                  InkWell(
                    key: Key('workHandler-${a.userId}'),
                    onTap: () => setState(() => _handler = _handler == a.userId ? null : a.userId),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 52),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: _handler == a.userId ? WebPalette.info50Xe8f0fe : null,
                        border: a == handlers.last ? null : const Border(bottom: BorderSide(color: ConnectWorkStyle.line)),
                      ),
                      child: Row(children: [
                        Container(
                          width: 18,
                          height: 18,
                          decoration: BoxDecoration(
                            color: _handler == a.userId ? ConnectWorkStyle.blue : Colors.white,
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: ConnectWorkStyle.blue, width: 2),
                          ),
                          child: _handler == a.userId ? const Icon(LucideIcons.check, size: 12, color: Colors.white) : null,
                        ),
                        const SizedBox(width: 10),
                        CircleAvatar(
                          radius: 16,
                          backgroundColor: a.free ? WebPalette.success100Xbbf7d0 : WebPalette.info300X93c5fd,
                          child: Text(_initials(a.name), style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: a.free ? WebPalette.success900X064e3b : WebPalette.info800X1e3a8a)),
                        ),
                        const SizedBox(width: 10),
                        Expanded(child: Text(a.name, style: const TextStyle(fontSize: 13.5, color: ConnectWorkStyle.ink))),
                        Text(
                          a.free ? 'connect.work.free'.tr() : 'connect.work.open_tickets'.tr(args: {'n': a.open}),
                          style: TextStyle(fontSize: 12, color: a.free ? ConnectWorkStyle.free : ConnectWorkStyle.muted),
                        ),
                      ]),
                    ),
                  ),
              ]),
      ),
      if (m.slaEnabled) ...[
        _label('connect.work.f_sla'.tr()),
        Row(children: [
          SizedBox(width: 86, child: TextField(key: const Key('workSlaResponse'), controller: _response, keyboardType: TextInputType.number, decoration: _input(), onChanged: (_) => setState(() {}))),
          const SizedBox(width: 6),
          Flexible(child: Text('connect.work.sla_minutes_resolve'.tr(), style: const TextStyle(fontSize: 13, color: ConnectWorkStyle.muted))),
          const SizedBox(width: 6),
          SizedBox(
            width: 86,
            child: TextField(key: const Key('workSlaResolve'), controller: _resolveHours, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: _input(), onChanged: (_) => setState(() {})),
          ),
          const SizedBox(width: 6),
          Text('connect.work.hours'.tr(), style: const TextStyle(fontSize: 13, color: ConnectWorkStyle.muted)),
        ]),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            '${slaMinutesText(_responseMinutes)} · Hạn xử lý ${slaMinutesText(_resolveHoursValue * 60)}',
            key: const Key('workSlaSummary'),
            style: const TextStyle(fontSize: 12, color: ConnectWorkStyle.muted),
          ),
        ),
      ],
    ];
  }

  static String _initials(String name) {
    final parts = name.replaceAll(RegExp(r'^(KS|KTV|Kỹ sư)\.?\s*', caseSensitive: false), '').trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    final last = parts.last;
    return (parts.length > 1 ? parts[parts.length - 2][0] + last[0] : last.substring(0, last.length > 1 ? 2 : 1)).toUpperCase();
  }

  // ---- Công việc

  List<Widget> _task() => [
    _label('connect.work.f_task_project'.tr()),
    Autocomplete<ConnectWorkProject>(
      initialValue: TextEditingValue(text: _project.text),
      optionsBuilder: (v) => _projects.where((p) => v.text.trim().isEmpty || '${p.code} ${p.name}'.toLowerCase().contains(v.text.trim().toLowerCase())),
      displayStringForOption: (p) => p.name,
      onSelected: (p) => setState(() {
        _projectId = p.id;
        _project.text = p.name;
      }),
      fieldViewBuilder: (context, controller, focus, onSubmit) => TextField(
        key: const Key('workProject'),
        controller: controller,
        focusNode: focus,
        decoration: _input(hint: 'connect.work.pick_project'.tr()),
        onChanged: (v) {
          setState(() {
            _projectId = '';
            _project.text = v;
          });
          _searchProjects(v);
        },
      ),
    ),
    ..._person('connect.work.f_assign_to'.tr()),
    Row(children: [
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [_label('connect.work.f_due'.tr()), _dateButton(const Key('workDue'), _dueDate, (v) => setState(() => _dueDate = v))])),
      const SizedBox(width: 8),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _label('connect.work.f_priority'.tr()),
          DropdownButtonFormField<String>(
            key: const Key('workTaskPriority'),
            isExpanded: true,
            initialValue: _taskPriority,
            decoration: _input(),
            items: [
              DropdownMenuItem(value: 'low', child: Text('connect.work.task_priority_low'.tr())),
              DropdownMenuItem(value: 'normal', child: Text('connect.work.task_priority_normal'.tr())),
              DropdownMenuItem(value: 'high', child: Text('connect.work.task_priority_high'.tr())),
              DropdownMenuItem(value: 'urgent', child: Text('connect.work.task_priority_urgent'.tr())),
            ],
            onChanged: (v) => setState(() => _taskPriority = v ?? 'normal'),
          ),
        ]),
      ),
    ]),
  ];

  List<Widget> _person(String label) => [
    _label(label),
    if (_assignee != null)
      Row(children: [
        Chip(label: Text(_assignee!.name)),
        TextButton(key: const Key('workPersonClear'), onPressed: () => setState(() => _assignee = null), child: Text('connect.work.remove'.tr())),
      ])
    else ...[
      TextField(
        key: const Key('workPersonSearch'),
        controller: _peopleQuery,
        decoration: _input(hint: 'connect.work.search_staff'.tr()),
        onChanged: (v) {
          setState(() {});
          _searchPeople(v);
        },
      ),
      if (_peopleQuery.text.trim().isNotEmpty)
        for (final p in _people.take(8))
          ListTile(
            key: Key('workPerson-${p.userId}'),
            dense: true,
            minTileHeight: 44,
            title: Text(p.name),
            onTap: () => setState(() {
              _assignee = p;
              _peopleQuery.clear();
            }),
          ),
    ],
  ];

  static String _display(String iso) {
    final p = iso.split('-');
    return p.length == 3 ? '${p[2]}/${p[1]}/${p[0]}' : iso;
  }

  Widget _dateButton(Key key, String value, ValueChanged<String> onPicked) => OutlinedButton(
    key: key,
    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46), alignment: Alignment.centerLeft, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
    onPressed: () async {
      final now = DateTime.now();
      final picked = await showDatePicker(context: context, initialDate: DateTime.tryParse(value) ?? now, firstDate: DateTime(now.year - 5), lastDate: DateTime(now.year + 10));
      if (picked != null) onPicked('${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}');
    },
    child: Text(value.isEmpty ? 'connect.work.pick_date'.tr() : _display(value), style: TextStyle(color: value.isEmpty ? ConnectWorkStyle.muted : ConnectWorkStyle.ink)),
  );

  List<Widget> _dates() {
    final contract = _kind == ConnectWorkKind.contract;
    return [
      Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _label((contract ? 'connect.work.f_valid_from' : 'connect.work.f_start').tr()),
            _dateButton(const Key('workStart'), _startDate, (v) => setState(() => _startDate = v)),
          ]),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _label((contract ? 'connect.work.f_valid_to' : 'connect.work.f_end').tr()),
            _dateButton(const Key('workEnd'), _endDate, (v) => setState(() => _endDate = v)),
          ]),
        ),
      ]),
    ];
  }

  // ---- Hoá đơn

  List<Widget> _invoice(ConnectWorkDraft d) => [
    _label('connect.work.f_contract'.tr()),
    DropdownButtonFormField<String>(
      key: const Key('workContract'),
      isExpanded: true,
      initialValue: _contractId.isEmpty ? null : _contractId,
      decoration: _input(hint: 'connect.work.pick_contract'.tr()),
      items: [for (final c in d.contracts) DropdownMenuItem(value: c.id, child: Text('${c.code} ${c.title} · ${c.statusLabel}', overflow: TextOverflow.ellipsis))],
      onChanged: (v) => _loadTerms(v ?? ''),
    ),
    _label('connect.work.f_term'.tr()),
    DropdownButtonFormField<String>(
      key: ValueKey('workTerm-$_contractId'),
      isExpanded: true,
      initialValue: _termId.isEmpty ? null : _termId,
      decoration: _input(hint: 'connect.work.pick_term'.tr()),
      items: [
        for (final t in _terms)
          DropdownMenuItem(value: t.id, child: Text('Đợt ${t.seq}: ${t.name} · ${formatMoney(t.amount)}đ · ${t.statusLabel}', overflow: TextOverflow.ellipsis)),
      ],
      onChanged: _contractId.isEmpty ? null : (v) => setState(() => _termId = v ?? ''),
    ),
  ];

  // ---- Hỗ trợ

  List<Widget> _support(ConnectWorkDraft d) => [
    _label('connect.work.f_items'.tr()),
    if (d.supportItems.isEmpty) Text('connect.work.items_none'.tr(), style: const TextStyle(fontSize: 12.5, color: ConnectWorkStyle.muted)),
    for (final i in d.supportItems)
      CheckboxListTile(
        key: Key('workItem-${i.key}'),
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        value: _picked.contains(i.key),
        onChanged: i.openCaseId != null ? null : (v) => setState(() => v == true ? _picked.add(i.key) : _picked.remove(i.key)),
        title: Text(
          '${i.materialName}${i.serial != null ? ' · ${i.serial}' : ' · SL ${i.quantity}'}${i.orderCode != null ? ' · ${i.orderCode}' : ''}',
          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
        ),
        subtitle: Text(i.openCaseId != null ? 'connect.work.item_open_case'.tr() : i.coverageText, style: const TextStyle(fontSize: 12)),
      ),
    _label('connect.work.f_cause'.tr()),
    DropdownButtonFormField<String>(
      key: const Key('workCause'),
      isExpanded: true,
      initialValue: d.supportCauses.any((c) => c.value == _cause) ? _cause : null,
      decoration: _input(),
      items: [for (final c in d.supportCauses) DropdownMenuItem(value: c.value, child: Text(c.label))],
      onChanged: (v) => setState(() => _cause = v ?? _cause),
    ),
    ..._person('connect.work.f_handler_person'.tr()),
  ];

  // ---------------------------------------------------------------- Đã tạo

  Widget _done(ConnectWorkCreated created) {
    final link = created.link;
    return ListView(
      key: const Key('workDone'),
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: ConnectWorkStyle.chipBackground(link.kind), borderRadius: BorderRadius.circular(10), border: Border.all(color: ConnectWorkStyle.chipOutline(link.kind))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text.rich(
              TextSpan(children: [
                ...connectIconPrefixSpans(link.icon, size: 15, color: ConnectWorkStyle.ink),
                TextSpan(text: '${link.code != null ? '${link.code} ' : ''}${link.title}'),
              ]),
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: ConnectWorkStyle.ink),
            ),
            if (workLinkSubtitle(link).isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(workLinkSubtitle(link), style: const TextStyle(fontSize: 13, color: ConnectWorkStyle.muted))),
          ]),
        ),
        if (created.warnings.isNotEmpty) ...[const SizedBox(height: 10), _warnings(created.warnings, key: const Key('workCreatedWarnings'))],
        const SizedBox(height: 16),
        if (link.recordId.isNotEmpty || (link.staffPath ?? '').isNotEmpty)
          OutlinedButton.icon(
            key: const Key('workOpenRecord'),
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            icon: BrandSlotIcon.lucide(MobileIconSlots.connectWorkOpenInErp, LucideIcons.externalLink, size: 18),
            label: Text('connect.work.open_in_erp'.tr()),
            onPressed: () => openConnectWorkLink(context, link, currentConversationId: widget.conversationId),
          ),
        const SizedBox(height: 8),
        FilledButton(
          key: const Key('workDoneClose'),
          style: FilledButton.styleFrom(backgroundColor: ConnectWorkStyle.blue, minimumSize: const Size.fromHeight(48)),
          onPressed: () => Navigator.of(context).pop(created),
          child: Text('connect.work.close'.tr()),
        ),
      ],
    );
  }
}
