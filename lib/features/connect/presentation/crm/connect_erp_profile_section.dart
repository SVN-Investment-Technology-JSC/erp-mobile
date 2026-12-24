import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../chat/presentation/widgets/components/chat_info_kit.dart';
import '../../data/connect_crm_services.dart';
import '../../domain/connect_crm_models.dart';
import '../../domain/connect_crm_repository.dart';
import 'connect_crm_dashboard_screen.dart';
import 'connect_cx_colors.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';

/// Ô chọn quyền của khách trong cổng (mẫu màn 5 "Quyền người được mời"): luôn có "Chỉ xem & chat"; "Phê duyệt chứng từ" kéo theo "Xem đơn hàng / hóa đơn".
class PortalPermissionChecks extends StatelessWidget {
  const PortalPermissionChecks({super.key, required this.value, required this.onChanged, this.enabled = true});
  final List<String> value;
  final ValueChanged<List<String>> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final v = normalizePortalPermissions(value);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final p in connectPortalPermissions)
          CheckboxListTile(
            key: Key('portalPerm_$p'),
            dense: true,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: v.contains(p),
            title: Text(connectPortalPermissionLabels[p]!, style: const TextStyle(fontSize: 14)),
            onChanged: !enabled || p == 'chat' ? null : (on) => onChanged(togglePortalPermission(v, p, on == true)),
          ),
      ],
    );
  }
}

/// Khách hàng CRM đã chọn + người liên hệ.
typedef CrmPick = ({ConnectCrmCustomerOption? customer, String? contactId});

/// Chọn khách hàng CRM + người liên hệ (dùng ở "Gắn khách hàng CRM", "Mời khách", khuyến mãi theo từng khách); tìm theo phạm vi CRM của chính nhân viên.
class CrmCustomerPicker extends StatefulWidget {
  const CrmCustomerPicker({super.key, required this.value, required this.onChanged, this.repository, this.withContacts = true});
  final CrmPick value;
  final ValueChanged<CrmPick> onChanged;
  final ConnectStaffCrmRepository? repository;
  final bool withContacts;

  @override
  State<CrmCustomerPicker> createState() => _CrmCustomerPickerState();
}

class _CrmCustomerPickerState extends State<CrmCustomerPicker> {
  final _q = TextEditingController();
  List<ConnectCrmCustomerOption> _options = const [];
  List<ConnectCrmContactOption> _contacts = const [];
  String? _error;
  Timer? _timer;
  String? _contactsFor;

  ConnectStaffCrmRepository get _repo => widget.repository ?? ConnectCrmServices.instance.staff;

  @override
  void initState() {
    super.initState();
    if (widget.value.customer == null) {
      _search();
    } else {
      _loadContacts();
    }
  }

  @override
  void didUpdateWidget(covariant CrmCustomerPicker old) {
    super.didUpdateWidget(old);
    if (widget.value.customer?.id != old.value.customer?.id) {
      if (widget.value.customer == null) {
        _search();
      } else {
        _loadContacts();
      }
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _q.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    try {
      final items = await _repo.customers(_q.text.trim());
      if (mounted) {
        setState(() {
          _options = items;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = connectCrmError(e, 'Không tìm được khách hàng CRM.'));
    }
  }

  Future<void> _loadContacts() async {
    final c = widget.value.customer;
    if (c == null || !widget.withContacts || _contactsFor == c.id) return;
    _contactsFor = c.id;
    try {
      final list = await _repo.contacts(c.id);
      if (mounted) setState(() => _contacts = list);
    } catch (_) {
      if (mounted) setState(() => _contacts = const []);
    }
  }

  @override
  Widget build(BuildContext context) {
    final picked = widget.value.customer;
    if (picked != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(child: Text(picked.label, key: const Key('crmPicked'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14))),
              TextButton(
                key: const Key('crmPickChange'),
                onPressed: () {
                  _contactsFor = null;
                  _contacts = const [];
                  widget.onChanged((customer: null, contactId: null));
                },
                child: const Text('Đổi'),
              ),
            ],
          ),
          if (widget.withContacts && _contacts.isNotEmpty)
            DropdownButtonFormField<String?>(
              key: const Key('crmContactSelect'),
              isExpanded: true,
              initialValue: _contacts.any((c) => c.id == widget.value.contactId) ? widget.value.contactId : null,
              decoration: const InputDecoration(labelText: 'Người liên hệ', isDense: true),
              items: [
                const DropdownMenuItem<String?>(value: null, child: Text('Không chọn')),
                for (final c in _contacts) DropdownMenuItem<String?>(value: c.id, child: Text('${c.fullName}${c.title == null ? '' : ' – ${c.title}'}', overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (id) => widget.onChanged((customer: picked, contactId: id)),
            ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          key: const Key('crmCustomerSearch'),
          controller: _q,
          decoration: const InputDecoration(hintText: 'Tìm mã, tên, MST khách hàng CRM', isDense: true, prefixIcon: Icon(LucideIcons.search, size: 20)),
          onChanged: (_) {
            _timer?.cancel();
            _timer = Timer(const Duration(milliseconds: 250), _search);
          },
        ),
        if (_error != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(_error!, style: const TextStyle(color: ConnectCx.danger, fontSize: 12.5))),
        for (final o in _options)
          ListTile(
            key: Key('crmOption_${o.id}'),
            dense: true,
            contentPadding: EdgeInsets.zero,
            minTileHeight: 48,
            title: Text(o.label, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: (o.primaryContactName ?? o.taxCode) == null ? null : Text([o.primaryContactName, if (o.taxCode != null) 'MST ${o.taxCode}'].whereType<String>().join(' · ')),
            onTap: () => widget.onChanged((customer: o, contactId: null)),
          ),
        if (_options.isEmpty && _error == null) const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text('Không có khách hàng CRM nào khớp.', style: TextStyle(color: WebPalette.neutral500, fontSize: 13))),
      ],
    );
  }
}

/// Ngăn "Gắn khách hàng CRM" (cũng là "Đổi liên kết"): gợi ý theo SĐT của khách, chọn khách hàng + người liên hệ + quyền cổng → `PUT customers/:id/crm-link`.
/// Trả liên kết mới, null khi đóng.
Future<ConnectCrmLinkView?> showCrmLinkSheet(BuildContext context, {required String customerId, required ConnectCrmLinkView view, ConnectStaffCrmRepository? repository}) {
  return showModalBottomSheet<ConnectCrmLinkView>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: _CrmLinkSheet(customerId: customerId, view: view, repository: repository ?? ConnectCrmServices.instance.staff),
    ),
  );
}

class _CrmLinkSheet extends StatefulWidget {
  const _CrmLinkSheet({required this.customerId, required this.view, required this.repository});
  final String customerId;
  final ConnectCrmLinkView view;
  final ConnectStaffCrmRepository repository;

  @override
  State<_CrmLinkSheet> createState() => _CrmLinkSheetState();
}

class _CrmLinkSheetState extends State<_CrmLinkSheet> {
  late CrmPick _pick = widget.view.link == null
      ? (customer: null, contactId: null)
      : (
          customer: ConnectCrmCustomerOption(id: widget.view.link!.crmCustomerId, code: widget.view.link!.crmCustomerCode ?? '', name: widget.view.link!.crmCustomerName ?? ''),
          contactId: widget.view.link!.crmContactId,
        );
  late List<String> _perms = widget.view.link == null ? List.of(connectLinkedDefaultPermissions) : List.of(widget.view.portalPermissions);
  bool _busy = false;
  String? _error;

  Future<void> _save() async {
    final c = _pick.customer;
    if (c == null || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final v = await widget.repository.setLink(widget.customerId, ConnectCrmLinkInput(crmCustomerId: c.id, crmContactId: _pick.contactId, portalPermissions: _perms));
      if (mounted) Navigator.of(context).pop(v);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = connectCrmError(e, 'Không gắn được.');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final suggestions = widget.view.suggestions;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('Gắn khách hàng CRM', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          if (_pick.customer == null && suggestions.isNotEmpty) ...[
            const Text('Gợi ý theo số điện thoại', style: TextStyle(fontWeight: FontWeight.w700)),
            for (final s in suggestions)
              ListTile(
                key: Key('crmSuggestion_${s.crmCustomerId}'),
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: BrandSlotIcon.lucide(MobileIconSlots.connectProfileCrmSuggestion, LucideIcons.smartphone, size: 20, color: WebPalette.info600X1d4ed8),
                title: Text('${s.crmCustomerCode} – ${s.crmCustomerName}${s.crmContactName == null ? '' : ' · ${s.crmContactName}'}', style: const TextStyle(color: WebPalette.info600X1d4ed8)),
                onTap: () => setState(() => _pick = (
                  customer: ConnectCrmCustomerOption(id: s.crmCustomerId, code: s.crmCustomerCode, name: s.crmCustomerName, primaryContactName: s.crmContactName),
                  contactId: s.crmContactId,
                )),
              ),
            const Divider(),
          ],
          CrmCustomerPicker(value: _pick, repository: widget.repository, onChanged: (v) => setState(() => _pick = v)),
          const SizedBox(height: 12),
          const Text('Quyền người được mời', style: TextStyle(fontWeight: FontWeight.w700)),
          const Text('Khách chỉ thấy đơn hàng, hợp đồng, chứng từ hướng ra khách của ĐÚNG khách hàng CRM này; không thấy giá vốn, ghi chú nội bộ.', style: TextStyle(fontSize: 12, color: WebPalette.neutral500)),
          PortalPermissionChecks(value: _perms, onChanged: (v) => setState(() => _perms = v)),
          if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(_error!, key: const Key('crmLinkError'), style: const TextStyle(color: ConnectCx.danger))),
          FilledButton(
            key: const Key('crmLinkSave'),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            onPressed: _pick.customer == null || _busy ? null : _save,
            child: Text(_busy ? 'Đang lưu…' : 'Gắn khách'),
          ),
        ],
      ),
    );
  }
}

/// Tháng trước dạng yyyy-mm và nhãn "T11" (nút "📊 Gửi công nợ" gửi đối chiếu công nợ tháng trước).
({String month, String label}) previousMonth(DateTime now) {
  final prev = DateTime(now.year, now.month - 1, 1);
  return (month: '${prev.year}-${prev.month.toString().padLeft(2, '0')}', label: 'T${prev.month}');
}

/// Khối "Hồ sơ ERP" ở màn "Thông tin khách" của NHÂN VIÊN (mẫu màn 7): KH0123 – Cty Minh Phát · Phụ trách · Công nợ · Đơn mở · Ticket, nút
/// Bảng đơn hàng / 📊 Gửi công nợ / Quyền khách / Đổi liên kết. Khách chưa gắn: một dòng "Gắn khách hàng CRM" (người có quyền `connect.crm.link`)
/// kèm gợi ý theo SĐT; không có quyền gắn hoặc CRM chưa bật cho công ty thì ẩn hẳn.
class ErpProfileSection extends StatefulWidget {
  const ErpProfileSection({super.key, required this.customerId, this.conversationId, this.repository, this.onOpenConversation, this.onChanged, this.now});

  /// Khách Connect (`customers/:id`).
  final String customerId;

  /// Hội thoại đang xem (để "Gửi công nợ" gửi thẻ vào đây).
  final String? conversationId;
  final ConnectStaffCrmRepository? repository;

  /// Mở một hội thoại khách (bảng điều khiển: "Chat 💬", chat riêng của đơn).
  final Future<void> Function(String conversationId)? onOpenConversation;
  final VoidCallback? onChanged;
  final DateTime Function()? now;

  @override
  State<ErpProfileSection> createState() => _ErpProfileSectionState();
}

class _ErpProfileSectionState extends State<ErpProfileSection> {
  ConnectCrmCapabilities? _caps;
  ConnectCrmLinkView? _view;
  ConnectErpProfile? _profile;
  bool _editingPerms = false;
  String? _error;
  String? _sent;

  ConnectStaffCrmRepository get _repo => widget.repository ?? ConnectCrmServices.instance.staff;

  @override
  void initState() {
    super.initState();
    _repo.capabilities().then((c) {
      if (mounted) setState(() => _caps = c);
    }).catchError((Object _) {});
    _load();
  }

  Future<void> _load() async {
    try {
      final v = await _repo.link(widget.customerId);
      if (!mounted) return;
      setState(() {
        _view = v;
        _profile = null;
      });
      final link = v.link;
      if (link != null && v.crmAvailable) {
        try {
          final p = await _repo.profile(link.crmCustomerId);
          if (mounted) setState(() => _profile = p);
        } catch (e) {
          if (mounted) setState(() => _error = connectCrmError(e, 'Không tải được hồ sơ ERP.'));
        }
      }
    } catch (_) {
      if (mounted) setState(() => _view = null);
    }
  }

  Future<void> _sendStatement(ConnectCrmLink link) async {
    final conv = widget.conversationId;
    if (conv == null) return;
    final m = previousMonth((widget.now ?? DateTime.now)());
    setState(() {
      _error = null;
      _sent = null;
    });
    try {
      await ConnectCrmServices.instance.staffCards.send(conv, source: 'crm.receivable_statement', recordId: '${link.crmCustomerId}:${m.month}');
      if (mounted) setState(() => _sent = 'Đã gửi đối chiếu công nợ ${m.label}');
      widget.onChanged?.call();
    } catch (e) {
      if (mounted) setState(() => _error = connectCrmError(e, 'Không gửi được công nợ.'));
    }
  }

  Future<void> _link() async {
    final v = _view;
    if (v == null) return;
    final next = await showCrmLinkSheet(context, customerId: widget.customerId, view: v, repository: _repo);
    if (next == null || !mounted) return;
    setState(() => _view = next);
    widget.onChanged?.call();
    await _load();
  }

  Future<void> _setPerms(List<String> perms) async {
    try {
      final v = await _repo.setPermissions(widget.customerId, perms);
      if (mounted) setState(() => _view = v);
      widget.onChanged?.call();
    } catch (e) {
      if (mounted) setState(() => _error = connectCrmError(e, 'Không lưu được quyền.'));
    }
  }

  Widget _kv(String k, String v, {Key? key}) => Padding(
    key: key,
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      children: [
        Text(k, style: const TextStyle(color: WebPalette.neutral500, fontSize: 13.5)),
        const SizedBox(width: 12),
        Expanded(child: Text(v, textAlign: TextAlign.end, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600))),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final v = _view;
    if (!(_caps?.crmAvailable ?? false) || v == null || !v.crmAvailable) return const SizedBox.shrink();
    final link = v.link;
    final p = _profile;
    final children = <Widget>[];
    if (link != null) {
      final name = p != null ? '${p.code} – ${p.name}' : (link.crmCustomerCode != null ? link.label : 'Đang tải…');
      children.addAll([
        Text(name, key: const Key('erpProfileName'), style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
        if (p != null) ...[
          _kv('Phụ trách', p.ownerName ?? '—'),
          if (link.crmContactName != null) _kv('Người liên hệ', link.crmContactName!),
          _kv('Công nợ', p.receivableBalance == null ? '—' : formatVndShort(p.receivableBalance!), key: const Key('erpProfileDebt')),
          _kv('Đơn mở', '${p.openOrders}'),
          _kv('Ticket', '${p.openWarranty}'),
        ],
        _kv('Quyền khách', v.portalPermissions.where((x) => x != 'chat').map((x) => connectPortalPermissionLabels[x]!).join(', ').ifEmpty(connectPortalPermissionLabels['chat']!)),
        if (_editingPerms) PortalPermissionChecks(key: const Key('erpProfilePerms'), value: v.portalPermissions, onChanged: _setPerms),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilledButton(
              key: const Key('erpProfileBoard'),
              style: FilledButton.styleFrom(visualDensity: VisualDensity.compact),
              onPressed: () => openCrmDashboard(context, crmCustomerId: link.crmCustomerId, repository: _repo, onOpenConversation: widget.onOpenConversation),
              child: const Text('Bảng đơn hàng'),
            ),
            if (p?.receivableBalance != null && widget.conversationId != null)
              OutlinedButton(key: const Key('erpProfileStatement'), style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact), onPressed: () => _sendStatement(link), child: const Text('📊 Gửi công nợ')),
            if (v.canEdit)
              OutlinedButton(
                key: const Key('erpProfilePermsToggle'),
                style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
                onPressed: () => setState(() => _editingPerms = !_editingPerms),
                child: Text(_editingPerms ? 'Xong' : 'Quyền khách'),
              ),
            if (v.canEdit) TextButton(key: const Key('erpProfileRelink'), onPressed: _link, child: const Text('Đổi liên kết')),
          ],
        ),
      ]);
    } else if (v.canEdit) {
      // Chưa gắn: một dòng "Gắn khách hàng CRM" (gợi ý theo SĐT ở dòng phụ), không câu giải thích.
      return Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: ChatInfoCollapsible(
          key: const Key('erpProfileSection'),
          toggleKey: const Key('infoErp-toggle'),
          title: 'Hồ sơ ERP',
          children: [
            ChatInfoTile(
              key: const Key('erpProfileLink'),
              icon: LucideIcons.briefcaseBusiness,
              slot: MobileIconSlots.connectProfileErp,
              title: 'Gắn khách hàng CRM',
              subtitle: v.suggestions.isEmpty ? null : 'Gợi ý: ${v.suggestions.map((s) => '${s.crmCustomerCode} – ${s.crmCustomerName}').join('; ')}',
              onTap: _link,
            ),
          ],
        ),
      );
    } else {
      // Chưa gắn và không có quyền gắn: không có gì để làm, ẩn hẳn.
      return const SizedBox.shrink();
    }
    if (_sent != null) children.add(Text(_sent!, key: const Key('erpProfileSent'), style: const TextStyle(color: WebPalette.success500X10b981, fontSize: 13)));
    if (_error != null) children.add(Text(_error!, key: const Key('erpProfileError'), style: const TextStyle(color: ConnectCx.danger, fontSize: 13)));
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: ChatInfoCollapsible(
        key: const Key('erpProfileSection'),
        toggleKey: const Key('infoErp-toggle'),
        title: 'Hồ sơ ERP',
        children: [Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children))],
      ),
    );
  }
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}
