import 'package:flutter/material.dart';

import '../../data/connect_crm_services.dart';
import '../../domain/connect_crm_models.dart';
import '../../domain/connect_crm_repository.dart';
import 'connect_cx_colors.dart';
import 'connect_erp_card.dart';
import 'connect_erp_profile_section.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

const Map<String, String> _audienceLabels = {
  'all': 'Tất cả khách đã gắn CRM',
  'groups': 'Theo nhóm khách hàng',
  'customers': 'Chọn từng khách hàng',
};

/// Mở "Thông báo chương trình khuyến mãi" (chỉ khi `crm/capabilities.canSendPromotions`, tức quyền `connect.promotion.send`).
Future<void> openConnectPromotionComposer(BuildContext context, {ConnectStaffCrmRepository? repository}) =>
    Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => ConnectPromotionComposerScreen(repository: repository)));

/// "Thông báo chương trình khuyến mãi" của NHÂN VIÊN (sơ đồ của user; web `PromotionComposerDialog`): tiêu đề, nội dung, ảnh (https), thời hạn, chương
/// trình ở danh mục CRM (tuỳ chọn); gửi tới tất cả khách đã gắn CRM / theo nhóm khách hàng / từng khách; xem trước thẻ 🎁 và số khách nhận; gửi →
/// mỗi khách một thẻ ở kênh chính kèm thông báo đẩy. Hạn mức đợt/ngày và số khách/đợt ở Cài đặt Khách hàng (máy chủ kiểm, báo lỗi).
class ConnectPromotionComposerScreen extends StatefulWidget {
  const ConnectPromotionComposerScreen({super.key, this.repository});
  final ConnectStaffCrmRepository? repository;

  @override
  State<ConnectPromotionComposerScreen> createState() => _ConnectPromotionComposerScreenState();
}

class _ConnectPromotionComposerScreenState extends State<ConnectPromotionComposerScreen> {
  final _title = TextEditingController();
  final _content = TextEditingController();
  final _image = TextEditingController();
  String? _from;
  String? _to;
  String? _crmPromotionId;
  List<ConnectCrmPromotion> _catalog = const [];
  String _kind = 'all';
  List<ConnectCrmGroup> _groups = const [];
  final Set<String> _groupIds = {};
  final List<ConnectCrmCustomerOption> _customers = [];
  ({int recipients, int skipped})? _count;
  List<ConnectPromotionView> _history = const [];
  bool _busy = false;
  String? _error;
  String? _done;
  ConnectCrmCapabilities? _caps;

  ConnectStaffCrmRepository get _repo => widget.repository ?? ConnectCrmServices.instance.staff;

  @override
  void initState() {
    super.initState();
    _repo.capabilities().then((c) => mounted ? setState(() => _caps = c) : null).catchError((Object _) => null);
    _repo.promotionCatalog().then((c) => mounted ? setState(() => _catalog = c) : null).catchError((Object _) => null);
    _repo.groups().then((g) => mounted ? setState(() => _groups = g) : null).catchError((Object _) => null);
    _repo.promotions().then((h) => mounted ? setState(() => _history = h) : null).catchError((Object _) => null);
    for (final c in [_title, _content, _image]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _content.dispose();
    _image.dispose();
    super.dispose();
  }

  ConnectPromotionAudience get _audience => switch (_kind) {
    'groups' => ConnectPromotionAudience.groups(_groupIds.toList()),
    'customers' => ConnectPromotionAudience.customers([for (final c in _customers) c.id]),
    _ => const ConnectPromotionAudience.all(),
  };

  bool get _valid =>
      _title.text.trim().isNotEmpty && _content.text.trim().isNotEmpty && (_kind == 'all' || (_kind == 'groups' ? _groupIds.isNotEmpty : _customers.isNotEmpty));

  ConnectCrmPromotion? get _crmPromotion => _catalog.where((p) => p.id == _crmPromotionId).firstOrNull;

  void _audienceChanged(VoidCallback f) => setState(() {
    f();
    _count = null;
  });

  Future<void> _preview() async {
    try {
      final c = await _repo.previewPromotion(_audience);
      if (mounted) setState(() => _count = c);
    } catch (e) {
      if (mounted) setState(() => _error = connectCrmError(e, 'Không đếm được số khách.'));
    }
  }

  Future<void> _send() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await _repo.sendPromotion(
        ConnectPromotionDraft(
          title: _title.text.trim(),
          content: _content.text.trim(),
          imageUrl: _image.text.trim().isEmpty ? null : _image.text.trim(),
          validFrom: _from,
          validTo: _to,
          crmPromotionId: _crmPromotionId,
          audience: _audience,
        ),
      );
      final history = await _repo.promotions().catchError((Object _) => _history);
      if (mounted) {
        setState(() {
          _done = 'Đã gửi tới ${r.recipients} khách${r.skipped > 0 ? ' (bỏ qua ${r.skipped} khách tắt nhận khuyến mãi hoặc chưa vào)' : ''}.';
          _history = history;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = connectCrmError(e, 'Không gửi được.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickDate(bool from) async {
    final now = DateTime.now();
    final current = DateTime.tryParse((from ? _from : _to) ?? '') ?? now;
    final d = await showDatePicker(context: context, initialDate: current, firstDate: DateTime(now.year - 1), lastDate: DateTime(now.year + 3));
    if (d != null) setState(() => from ? _from = isoDay(d) : _to = isoDay(d));
  }

  @override
  Widget build(BuildContext context) {
    final caps = _caps;
    final title = _title.text.trim();
    final content = _content.text.trim();
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0.5,
        title: const Text('Thông báo chương trình khuyến mãi', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: WebPalette.neutral900)),
      ),
      body: caps != null && !caps.canSendPromotions
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('Bạn chưa có quyền gửi thông báo khuyến mãi (connect.promotion.send).', key: Key('promoNoPermission'), textAlign: TextAlign.center, style: TextStyle(color: WebPalette.neutral500)),
              ),
            )
          : ListView(
              key: const Key('promoForm'),
              padding: const EdgeInsets.all(16),
              children: [
                TextField(
                  key: const Key('promoTitle'),
                  controller: _title,
                  maxLength: connectPromotionTitleMax,
                  decoration: const InputDecoration(labelText: 'Tiêu đề', hintText: 'VD: Giảm 10% gói bảo trì 2027', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('promoContent'),
                  controller: _content,
                  maxLength: connectPromotionContentMax,
                  minLines: 3,
                  maxLines: 8,
                  decoration: const InputDecoration(labelText: 'Nội dung', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('promoImage'),
                  controller: _image,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(labelText: 'Ảnh (đường dẫn https, không bắt buộc)', hintText: 'https://…', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: OutlinedButton(key: const Key('promoFrom'), onPressed: () => _pickDate(true), child: Text('Áp dụng từ ${_from == null ? '…' : formatDate(_from)}'))),
                    const SizedBox(width: 8),
                    Expanded(child: OutlinedButton(key: const Key('promoTo'), onPressed: () => _pickDate(false), child: Text('đến ${_to == null ? '…' : formatDate(_to)}'))),
                  ],
                ),
                if (_catalog.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String?>(
                    key: const Key('promoCatalog'),
                    initialValue: _crmPromotionId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Chương trình ở danh mục CRM (tuỳ chọn)'),
                    items: [
                      const DropdownMenuItem<String?>(value: null, child: Text('Không gắn')),
                      for (final p in _catalog) DropdownMenuItem<String?>(value: p.id, child: Text('${p.code} – ${p.name}', overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: (v) => setState(() => _crmPromotionId = v),
                  ),
                ],
                const SizedBox(height: 12),
                const Text('Gửi tới', style: TextStyle(fontWeight: FontWeight.w700)),
                RadioGroup<String>(
                  groupValue: _kind,
                  onChanged: (v) => _audienceChanged(() => _kind = v ?? 'all'),
                  child: Column(
                    children: [
                      for (final e in _audienceLabels.entries)
                        RadioListTile<String>(key: Key('promoAudience_${e.key}'), dense: true, contentPadding: EdgeInsets.zero, value: e.key, title: Text(e.value)),
                    ],
                  ),
                ),
                if (_kind == 'groups') ...[
                  for (final g in _groups)
                    CheckboxListTile(
                      key: Key('promoGroup_${g.id}'),
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: _groupIds.contains(g.id),
                      title: Text('${g.name} (${g.customerCount} khách hàng)'),
                      onChanged: (on) => _audienceChanged(() => on == true ? _groupIds.add(g.id) : _groupIds.remove(g.id)),
                    ),
                  if (_groups.isEmpty) const Text('Chưa có nhóm khách hàng ở CRM.', style: TextStyle(color: WebPalette.neutral500)),
                ],
                if (_kind == 'customers') ...[
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final c in _customers)
                        InputChip(key: Key('promoCustomer_${c.id}'), label: Text(c.label), onDeleted: () => _audienceChanged(() => _customers.removeWhere((x) => x.id == c.id))),
                    ],
                  ),
                  CrmCustomerPicker(
                    value: (customer: null, contactId: null),
                    repository: _repo,
                    withContacts: false,
                    onChanged: (v) {
                      final c = v.customer;
                      if (c != null && !_customers.any((x) => x.id == c.id)) _audienceChanged(() => _customers.add(c));
                    },
                  ),
                ],
                if (title.isNotEmpty && content.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const Text('Xem trước', style: TextStyle(fontWeight: FontWeight.w700)),
                  ConnectErpCard(
                    key: const Key('promoPreview'),
                    wide: true,
                    side: 'customer',
                    card: buildPromotionPreview(title: title, content: content, imageUrl: _image.text.trim().isEmpty ? null : _image.text.trim(), validFrom: _from, validTo: _to, crmPromotion: _crmPromotion),
                  ),
                ],
                if (_count != null) Text('Sẽ gửi tới ${_count!.recipients} khách${_count!.skipped > 0 ? ' · bỏ qua ${_count!.skipped}' : ''}.', key: const Key('promoCount')),
                if (_error != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(_error!, key: const Key('promoError'), style: const TextStyle(color: ConnectCx.danger))),
                if (_done != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(_done!, key: const Key('promoDone'), style: const TextStyle(color: WebPalette.success500X10b981))),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: OutlinedButton(key: const Key('promoPreviewCount'), onPressed: !_valid || _busy ? null : _preview, child: const Text('Xem số khách nhận'))),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton(
                        key: const Key('promoSend'),
                        onPressed: !_valid || _busy || _done != null ? null : _send,
                        child: Text(_busy ? 'Đang gửi…' : 'Gửi thông báo'),
                      ),
                    ),
                  ],
                ),
                if (_history.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  const Text('Đã gửi gần đây', style: TextStyle(fontWeight: FontWeight.w700)),
                  for (final h in _history.take(10))
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text('🎁 ${h.title}'),
                      subtitle: Text('${h.recipients} khách · ${h.createdByName} · ${formatDate(h.createdAt.length >= 10 ? h.createdAt.substring(0, 10) : h.createdAt)}'),
                    ),
                ],
              ],
            ),
    );
  }
}
